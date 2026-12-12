#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Mantenimiento de impresoras HP (HPLIP) para el panel de Quickshell.

Usa los mismos comandos que funcionan a mano:
    hp-clean -p COLA -i   (niveles 1, 2 y opcionalmente 3)
    hp-align -p COLA -i   (hoja de alineacion + escaneo en el panel)
y luego imprime la pagina de prueba con `lp` (evita el bug de hp-clean con
`gunzip ... | lpr`).

Subcomandos:
    status                     Estado de la impresora y la calibracion.
    align                      Alinea cabezales (requiere poner la hoja y pulsar Color Copy).
    unclog --mode soft|hard    Destapa cabezales/tubos y al final imprime una prueba.

Salida para el panel (stdout, una linea por evento):
    STEP|texto    paso en progreso
    WAIT|texto    esperando una accion del usuario
    DONE|texto    tarea terminada con exito
    ERROR|texto   tarea fallida

Log: ~/.config/quickshell/logs/printer-maintenance.log
"""

import argparse
import fcntl
import os
import pty
import re
import select
import shutil
import signal
import subprocess
import sys
import time

LOG_PATH = os.path.join(
    os.path.expanduser("~"), ".config", "quickshell", "logs", "printer-maintenance.log"
)
LOCK_PATH = os.path.join(
    os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "qs-printer-maintenance.lock"
)
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
TEST_PAGE = os.path.join(SCRIPT_DIR, "assets", "printer-test.png")

ENV = os.environ.copy()
ENV["LC_ALL"] = "C"

PRINT_TIMEOUT = 300
ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


class MaintError(Exception):
    pass


def stamp():
    return time.strftime("%Y-%m-%d %H:%M:%S")


def _write_log(kind, text):
    try:
        os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)
        with open(LOG_PATH, "a", encoding="utf-8") as fh:
            fh.write("%s %-5s %s\n" % (stamp(), kind, text))
    except OSError:
        pass


def emit(kind, text):
    print("%s|%s" % (kind, text), flush=True)
    _write_log(kind, text)


def step(text):
    emit("STEP", text)


def wait_for_user(text):
    emit("WAIT", text)


def done(text):
    emit("DONE", text)


def fail(text):
    emit("ERROR", text)


def run_cmd(cmd, timeout=60):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, env=ENV, timeout=timeout)
    except FileNotFoundError:
        raise MaintError("No se encontro el comando %s" % cmd[0])
    except subprocess.TimeoutExpired:
        raise MaintError("El comando %s no respondio a tiempo" % cmd[0])


def resolve_printer(name=None):
    if shutil.which("lpstat") is None:
        raise MaintError("No esta instalado CUPS (falta lpstat)")

    if not name:
        res = run_cmd(["lpstat", "-d"])
        m = re.search(r"system default destination:\s*(\S+)", res.stdout)
        if not m:
            raise MaintError("No hay impresora predeterminada en CUPS")
        name = m.group(1)

    res = run_cmd(["lpstat", "-v", name])
    m = re.search(r"device for \S+:\s*(\S+)", res.stdout)
    if not m:
        raise MaintError("No se pudo obtener la URI de la cola %s" % name)
    uri = m.group(1)
    if not uri.startswith("hp:/"):
        raise MaintError(
            "La cola %s no usa el backend HP (URI: %s). Reinstalala con HPLIP." % (name, uri)
        )
    return name, uri


def queue_text(printer):
    return run_cmd(["lpstat", "-p", printer]).stdout.strip() or "(sin datos)"


def queue_enabled(printer):
    text = queue_text(printer).lower()
    return "disabled" not in text and "deshabilitada" not in text


# ---------------------------------------------------------------------------
# HPLIP / LEDM (solo para consultar estado y calibrar)
# ---------------------------------------------------------------------------

class Hp:
    def __init__(self, uri, printer):
        sys.path.insert(0, "/usr/share/hplip")
        try:
            from base import device, status
        except Exception as exc:
            raise MaintError("No se pudo cargar HPLIP: %s" % exc)
        self.device_mod = device
        self.status = status
        self.uri = uri
        self.printer = printer
        try:
            self.dev = device.Device(uri, printer)
        except Exception as exc:
            raise MaintError("No se pudo abrir el dispositivo HP: %s" % exc)

    def open(self):
        try:
            self.dev.open()
        except Exception as exc:
            raise MaintError("Impresora ocupada o desconectada (%s)" % exc)

    def close(self):
        try:
            self.dev.close()
        except Exception:
            pass

    def read(self, path):
        self.open()
        raw = self.status.StatusType10FetchUrl(self.dev.getEWSUrl_LEDM, path)
        if not raw:
            raise MaintError("La impresora no respondio a %s" % path)
        return raw.decode("utf-8", "replace")

    def state(self):
        xml = self.read("/DevMgmt/ProductStatusDyn.xml")
        statuses = re.findall(r"<pscat:StatusCategory>([^<]+)</pscat:StatusCategory>", xml)
        alerts = re.findall(r"<ad:ProductStatusAlertID>([^<]+)</ad:ProductStatusAlertID>", xml)
        return statuses, alerts

    def calibration(self):
        xml = self.read("/Calibration/State")
        m = re.search(r"<CalibrationState[^>]*>([^<]+)</CalibrationState>", xml)
        return m.group(1) if m else ""


ERROR_WORDS = (
    "jam", "paperjam", "carriagejam", "papererror", "dooropen", "coveropen",
    "error", "failure", "incompatible", "cartridge",
)


def error_alerts(alerts):
    found = []
    for alert in alerts:
        low = alert.lower()
        if low == "genuinehp":
            continue
        if any(word in low for word in ERROR_WORDS):
            found.append(alert)
    return found


def ensure_ready(hp, timeout=120):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            statuses, alerts = hp.state()
        except MaintError:
            time.sleep(3)
            continue
        bad = error_alerts(alerts)
        if bad:
            raise MaintError("La impresora reporta un error: %s" % ", ".join(bad))
        if "ready" in statuses:
            return
        time.sleep(3)
    raise MaintError("La impresora no esta lista (inicializando, calibrando u ocupada)")


# ---------------------------------------------------------------------------
# Automatizacion de hp-clean / hp-align por pseudo-terminal
# ---------------------------------------------------------------------------

def run_pty(cmd, answers, timeout, on_answer=None, on_output=None):
    """Ejecuta un comando interactivo respondiendo prompts conocidos.

    answers: lista de (texto_prompt, respuesta, etiqueta).
    Devuelve (exit_code, cantidad_de_prompts_respondidos).
    """
    if shutil.which(cmd[0]) is None:
        raise MaintError("No se encontro el comando %s" % cmd[0])

    master, slave = pty.openpty()
    pid = os.fork()
    if pid == 0:  # hijo
        os.setsid()
        os.dup2(slave, 0)
        os.dup2(slave, 1)
        os.dup2(slave, 2)
        os.close(master)
        os.close(slave)
        try:
            os.execvp(cmd[0], cmd)
        finally:
            os._exit(127)
    os.close(slave)

    answered = 0
    pending = ""
    status = None
    deadline = time.time() + timeout
    old_handlers = {}

    def _on_signal(signum, _frame):
        try:
            os.killpg(pid, signal.SIGTERM)
        except OSError:
            pass
        raise KeyboardInterrupt

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        try:
            old_handlers[sig] = signal.signal(sig, _on_signal)
        except (ValueError, OSError):
            pass

    try:
        while time.time() < deadline:
            r, _, _ = select.select([master], [], [], 1.0)
            if r:
                try:
                    chunk = os.read(master, 4096)
                except OSError:
                    chunk = b""
                if not chunk:
                    break
                text = ANSI_RE.sub("", chunk.decode("utf-8", "replace"))
                _write_log("RAW", text.strip().replace("\n", " | "))
                pending += text
                if on_output is not None:
                    on_output(text, pending)

                while True:
                    found = []
                    for token, resp, label in answers:
                        pos = pending.find(token)
                        if pos >= 0:
                            found.append((pos, token, resp, label))
                    if not found:
                        break
                    pos, token, resp, label = min(found, key=lambda item: item[0])
                    try:
                        os.write(master, resp.encode())
                    except OSError:
                        break
                    answered += 1
                    if on_answer is not None:
                        on_answer(label)
                    pending = pending[pos + len(token):]

                if len(pending) > 8000:
                    pending = pending[-8000:]

            done_pid, st = os.waitpid(pid, os.WNOHANG)
            if done_pid == pid:
                status = st
                break
    finally:
        if status is None:
            try:
                os.killpg(pid, signal.SIGTERM)
            except OSError:
                pass
            try:
                _, status = os.waitpid(pid, 0)
            except ChildProcessError:
                status = None
        for sig, handler in old_handlers.items():
            try:
                signal.signal(sig, handler)
            except (ValueError, OSError):
                pass
        try:
            os.close(master)
        except OSError:
            pass

    if status is None:
        raise MaintError("%s no respondio a tiempo" % cmd[0])
    code = os.waitstatus_to_exitcode(status)
    return code, answered


# ---------------------------------------------------------------------------
# Impresion
# ---------------------------------------------------------------------------

def print_page(printer, path, label):
    if not os.path.isfile(path):
        raise MaintError("No existe la pagina de prueba: %s" % path)
    res = run_cmd(
        ["lp", "-d", printer, "-o", "media=A4", "-o", "fit-to-page", path],
        timeout=60,
    )
    if res.returncode != 0:
        raise MaintError("No se pudo enviar a imprimir: %s" % (res.stderr.strip() or res.stdout.strip()))

    m = re.search(r"request id is (\S+)", res.stdout)
    job = m.group(1) if m else None
    step("%s (trabajo %s)" % (label, job or "en cola"))

    deadline = time.time() + PRINT_TIMEOUT
    while time.time() < deadline:
        queue = run_cmd(["lpstat", "-o", printer]).stdout
        if job:
            if job not in queue:
                return
        elif not queue.strip():
            return
        state = queue_text(printer).lower()
        if "disabled" in state or "stopped" in state:
            raise MaintError("La cola de impresion se detuvo durante la prueba")
        time.sleep(3)
    raise MaintError("La pagina de prueba no termino de imprimirse a tiempo")


# ---------------------------------------------------------------------------
# Comandos
# ---------------------------------------------------------------------------

def cmd_status(printer, uri, dry_run):
    step("Impresora: %s" % printer)
    step("URI: %s" % uri)
    step("Cola: %s" % queue_text(printer))
    if dry_run:
        done("Comprobacion en seco completada")
        return

    hp = Hp(uri, printer)
    try:
        ensure_ready(hp)
        statuses, alerts = hp.state()
        real_alerts = [a for a in alerts if a.lower() != "genuinehp"]
        step("Estado: %s" % (", ".join(statuses) or "desconocido"))
        step("Alertas: %s" % (", ".join(real_alerts) or "ninguna"))
        step("Calibracion: %s" % (hp.calibration() or "desconocida"))
    finally:
        hp.close()
    done("Estado consultado")


def cmd_align(printer, uri, dry_run):
    step("Preparando alineacion de %s" % printer)
    if dry_run:
        step("Se ejecutaria: hp-align -p %s -i" % printer)
        step("Se imprimiria la hoja de alineacion")
        wait_for_user("Se pediria poner la hoja boca abajo y pulsar Color Copy")
        done("Alineacion simulada (dry-run)")
        return

    hp = Hp(uri, printer)
    try:
        ensure_ready(hp)
        current = hp.calibration()
        if current == "ScanError":
            step("Aviso: la calibracion anterior quedo en ScanError; se intenta de nuevo")
    finally:
        hp.close()

    flags = {"instructions": False}

    def on_output(_text, tail):
        if not flags["instructions"] and "Follow these steps" in tail:
            flags["instructions"] = True
            wait_for_user(
                "Pone la hoja de alineacion boca abajo en el escaner y pulsa Color Copy."
            )

    step("Imprimiendo hoja de alineacion con hp-align...")
    code, answered = run_pty(
        ["hp-align", "-p", printer, "-i"],
        [("Press <enter> to continue or 'q' to quit", "\n", "prompt")],
        timeout=300,
        on_output=on_output,
    )
    if answered == 0:
        raise MaintError("hp-align no llego a imprimir la hoja (impresora ocupada)")
    if code != 0:
        raise MaintError("hp-align termino con error (codigo %d)" % code)

    if not flags["instructions"]:
        wait_for_user(
            "Pone la hoja de alineacion boca abajo en el escaner y pulsa Color Copy."
        )

    step("Hoja enviada; esperando que el escaner complete la alineacion...")
    hp = Hp(uri, printer)
    try:
        deadline = time.time() + 360
        while time.time() < deadline:
            try:
                cal = hp.calibration()
            except MaintError:
                time.sleep(4)
                continue
            if cal == "CalibrationValid":
                done("Alineacion completada y verificada.")
                return
            if cal == "ScanError":
                raise MaintError(
                    "El escaneo de la hoja fallo (ScanError). Pulsa Cancelar en la impresora y reintenta."
                )
            time.sleep(4)
        raise MaintError("La alineacion no termino a tiempo. Revisa la hoja y pulsa Color Copy.")
    finally:
        hp.close()


def cmd_unclog(printer, uri, mode, dry_run):
    hard = mode == "hard"
    step("Destapado %s de %s" % ("intenso" if hard else "suave", printer))
    if hard:
        step("Modo intenso: incluye nivel 3 y 2 purgas; usa bastante tinta")

    if dry_run:
        step("Se ejecutaria: hp-clean -p %s -i (niveles 1 y 2)" % printer)
        if hard:
            step("Se agregaria el nivel 3 (wipe & spit) y 2 paginas de purga cian")
        step("Al final se imprimiria la pagina de prueba")
        done("Destapado simulado (dry-run)")
        return

    hp = Hp(uri, printer)
    try:
        ensure_ready(hp)
    finally:
        hp.close()

    answers = [
        ("Ready to perform level 3", "q\n" if not hard else "\n", "level3"),
        ("Ready to perform level 2", "\n", "level2"),
        ("Press <enter> to continue or 'q' to quit", "\n", "prompt"),
    ]
    flags = {"level1": False}

    def on_answer(label):
        if label == "level2":
            step("Cebando cabezales para empujar tinta (nivel 2)...")
        elif label == "level3":
            step("Wipe & spit: limpieza profunda (nivel 3)..." if hard else "Omitiendo nivel 3 (modo suave)")
        elif label == "prompt" and not flags["level1"]:
            flags["level1"] = True
            step("Limpiando inyectores (nivel 1)...")

    step("Ejecutando hp-clean (la impresora va a trabajar varios minutos)...")
    code, answered = run_pty(
        ["hp-clean", "-p", printer, "-i"],
        answers,
        timeout=900,
        on_answer=on_answer,
    )
    if answered == 0:
        raise MaintError("hp-clean no pudo iniciar la limpieza (impresora ocupada)")
    if code != 0:
        step("Aviso: hp-clean devolvio codigo %d (el fallo de su pagina de prueba es conocido)" % code)

    if hard:
        step("Imprimiendo purga cian 1/2...")
        print_page(printer, TEST_PAGE, "Purga cian 1/2")
        step("Imprimiendo purga cian 2/2...")
        print_page(printer, TEST_PAGE, "Purga cian 2/2")

    step("Imprimiendo pagina de prueba final...")
    print_page(printer, TEST_PAGE, "Pagina de prueba")
    done(
        "Destapado %s completado. Revisa la pagina: el cian debe salir continuo."
        % ("intenso" if hard else "suave")
    )


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def parse_args(argv):
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--printer", default=argparse.SUPPRESS, help="cola CUPS a usar")
    common.add_argument(
        "--dry-run", action="store_true", default=argparse.SUPPRESS, help="no toca la impresora"
    )

    parser = argparse.ArgumentParser(
        description="Mantenimiento de impresoras HP para Quickshell",
        parents=[common],
    )
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status", parents=[common], help="estado de la impresora")
    sub.add_parser("align", parents=[common], help="alinear cabezales")
    unclog = sub.add_parser("unclog", parents=[common], help="destapar cabezales y tubos")
    unclog.add_argument(
        "--mode", choices=("soft", "hard"), default="soft", help="suave (rapido) o intenso"
    )

    args = parser.parse_args(argv)
    if not hasattr(args, "printer"):
        args.printer = None
    if not hasattr(args, "dry_run"):
        args.dry_run = False
    return args


def acquire_lock():
    try:
        fd = os.open(LOCK_PATH, os.O_CREAT | os.O_RDWR, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return fd
    except BlockingIOError:
        raise MaintError("Ya hay una tarea de mantenimiento en curso")
    except OSError as exc:
        raise MaintError("No se pudo crear el bloqueo: %s" % exc)


def main(argv=None):
    args = parse_args(argv if argv is not None else sys.argv[1:])
    lock_fd = None
    try:
        lock_fd = acquire_lock()
        printer, uri = resolve_printer(args.printer)

        if not args.dry_run and not queue_enabled(printer):
            raise MaintError(
                "La cola %s esta deshabilitada. Reactivala antes de continuar." % printer
            )

        if args.command == "status":
            cmd_status(printer, uri, args.dry_run)
        elif args.command == "align":
            cmd_align(printer, uri, args.dry_run)
        elif args.command == "unclog":
            cmd_unclog(printer, uri, args.mode, args.dry_run)
        else:
            raise MaintError("Comando desconocido")
        return 0
    except MaintError as exc:
        fail(str(exc))
        return 1
    except KeyboardInterrupt:
        fail("Cancelado por el usuario")
        return 130
    except Exception as exc:
        fail("Error inesperado: %s: %s" % (type(exc).__name__, exc))
        return 1
    finally:
        if lock_fd is not None:
            try:
                os.close(lock_fd)
            except OSError:
                pass


if __name__ == "__main__":
    sys.exit(main())
