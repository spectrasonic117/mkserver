import asyncio
import psutil
import time
import re
import shlex
from datetime import datetime
from textual.app import App, ComposeResult
from textual.containers import Vertical, Horizontal, Container
from textual.widgets import Static, Button, Footer, RichLog, Input, Header
from rich.text import Text

# ╔══════════════════════════════════════════════════════════════╗
# ║  MkServer TUI — Remake vistoso con esencia Minecraft       ║
# ║  Paleta: grass/dirt/stone/gold + estados por color         ║
# ╚══════════════════════════════════════════════════════════════╝

CSS = """
/* ── Base ─────────────────────────────────────────────── */
Screen {
    background: #0f1113;
    layout: grid;
    grid-size: 5 3;
    grid-rows: 1 4 1fr;
    grid-columns: 2fr 1fr 1fr 1fr 1fr;
}

/* ── Header superior (logo + titulo) ──────────────────── */
#top-header {
    column-span: 5;
    row-span: 1;
    height: 1;
    background: #1a1e1a;
    color: #5DA130;
    text-align: center;
    text-style: bold;
    padding: 0;
    border: none;
}
#top-header-inner {
    width: 100%;
    height: 100%;
    content-align: center middle;
}

/* ── Stats hardware (barra superior) ─────────────────── */
#hardware-panel {
    column-span: 5;
    row-span: 1;
    height: 100%;
    background: #1a1e22;
    border: round #2a3a2a;
    border-title-color: #5DA130;
    border-title-style: bold;
    padding: 0 1;
    content-align: center middle;
}

/* ── Consola ─────────────────────────────────────────── */
#console-panel {
    column-span: 3;
    row-span: 1;
    height: 100%;
    background: #0a0a0a;
    border: round #3a5a3a;
    border-title-color: #5DA130;
    border-title-style: bold;
    padding: 0;
}
#console-log {
    height: 1fr;
    background: #0a0a0a;
    scrollbar-gutter: stable;
    border: none;
    padding: 0 1;
}
#console-input {
    border: none;
    background: #1e2a1e;
    color: #e0e0e0;
    height: 3;
    padding: 0 1;
}
#console-input:focus {
    background: #2a3a2a;
    border: none;
}
#console-input--placeholder {
    color: #6a7a6a;
}

/* ── Columna central (estado + uptime + opciones) ───── */
#status-container {
    column-span: 1;
    row-span: 1;
    height: 100%;
    background: transparent;
}

.middle-box {
    width: 100%;
    background: #161a16;
    border: round #2a3a2a;
    border-title-color: #5DA130;
    border-title-style: bold;
    padding: 0 1;
    margin-bottom: 1;
}

#status-box {
    height: 11fr;
    background: #1a1e1a;
    border: round #2d4a2d;
}
#status-box.status-running  { border: round #5DA130; }
#status-box.status-paused   { border: round #DAA520; }
#status-box.status-stopped  { border: round #8B3A3A; }

#uptime-box {
    height: 5fr;
    background: #1a1e22;
    border: round #2a3a4a;
    border-title-color: #55CDF2;
}
#options-box {
    height: 8fr;
    background: #1e1a16;
    border: round #4a3a1a;
    border-title-color: #FFD700;
}

/* ── Panel jugadores ────────────────────────────────── */
#players-panel {
    column-span: 1;
    row-span: 1;
    height: 100%;
    background: #0f1410;
    border: round #2a4a2a;
    border-title-color: #5DA130;
    border-title-style: bold;
    padding: 0 1;
}

/* ── Tipografia ──────────────────────────────────────── */
.title {
    text-style: bold;
    color: #5DA130;
}

#status-text {
    text-align: center;
    text-style: bold;
    margin-top: 1;
    margin-bottom: 1;
}
.status-offline  { color: #ff5555; }
.status-running  { color: #55ff55; }
.status-paused   { color: #ffaa00; }
.status-starting { color: #55aaff; }
.status-stopping { color: #ffaa55; }

#uptime-text {
    color: #55CDF2;
    text-align: center;
    text-style: bold;
    margin-top: 1;
}
#uptime-sub {
    color: #6a7a8a;
    text-align: center;
    margin-top: 0;
}
.player-count-badge {
    color: #FFD700;
    text-style: bold;
}

/* ── Botones ─────────────────────────────────────────── */
Button {
    width: 100%;
    height: 3;
    margin-top: 1;
    border: solid #2a4a2a;
    background: #1a2a1a;
    color: #c0d0c0;
    text-style: bold;
}
Button:hover {
    background: #5DA130;
    color: #0a0a0a;
    border: solid #5DA130;
}
Button:focus {
    background: #1e3a1e;
    color: #ffffff;
    border: solid #5DA130;
    text-style: bold;
}
Button:focus:hover {
    background: #5DA130;
    color: #000000;
}
#btn-start {
    border: solid #2d6a2d;
    background: #1a3a1a;
}
#btn-start:hover {
    background: #3a8a3a;
    border: solid #5DA130;
}
#btn-stop {
    border: solid #6a2a2a;
    background: #2a1a1a;
    color: #ffaaaa;
}
#btn-stop:hover {
    background: #8B3A3A;
    color: white;
    border: solid #ff5555;
}
.option-btn {
    margin-top: 1;
    border: solid #4a3a1a;
    background: #1e1e12;
    color: #d0c080;
}
.option-btn:hover {
    background: #FFD700;
    color: #1a1a0a;
    border: solid #FFD700;
}

/* ── Footer ──────────────────────────────────────────── */
Footer {
    background: #1a1e1a;
    color: #5DA130;
}
Footer > .footer--highlight {
    background: #5DA130;
    color: #0a0a0a;
}
"""

class McManagerApp(App):
    CSS = CSS
    TITLE = "MkServer — Minecraft Server Manager"
    SUB_TITLE = "by Spectrasonic"

    BINDINGS = [
        ("f1", "start_server", "Start/Restart"),
        ("f2", "stop_server", "Stop"),
        ("f4", "test_player", "Test Player"),
        ("q", "quit", "Quit"),
    ]

    def __init__(self):
        super().__init__()
        self.server_process = None
        self.server_pid = None
        self.server_psutil = None
        self.server_start_time = None

        self.allocated_ram = 2
        self.active_ram = 2
        self.jvm_args = ""

        self.input_mode = "command"
        self.current_status = "offline"

        self.online_players = set()
        self.join_regex = re.compile(r": ([a-zA-Z0-9_]{3,16}) joined the game")
        self.leave_regex = re.compile(r": ([a-zA-Z0-9_]{3,16}) left the game")

    # ── Layout ──────────────────────────────────────────────
    def compose(self) -> ComposeResult:
        # Header superior con identidad
        yield Static(" ⬢ MkServer  ✦  by Spectrasonic  ⬢    \\[F1] Start  \\[F2] Stop  \\[Q] Quit ", id="top-header")

        # Barra de hardware (ocupa todo el ancho, fila 2)
        yield Static(" Cargando estadísticas del sistema… ", id="hardware-panel")

        # Consola principal (izquierda, 3 columnas)
        with Vertical(id="console-panel"):
            yield RichLog(id="console-log", wrap=True, highlight=True, markup=True)
            yield Input(placeholder="▸ Escribe un comando y presiona Enter…", id="console-input")

        # Columna central: estado + uptime + opciones
        with Vertical(id="status-container"):
            with Vertical(id="status-box", classes="middle-box"):
                yield Static(" ● Estado", classes="title")
                yield Static("○ Offline", id="status-text")
                yield Button("▶ Start  (F1)", id="btn-start")
                yield Button("■ Stop   (F2)", id="btn-stop")

            with Vertical(id="uptime-box", classes="middle-box"):
                yield Static(" ◷ Tiempo activo", classes="title")
                yield Static("00:00:00", id="uptime-text")
                yield Static("Iniciado: --:--", id="uptime-sub")

            with Vertical(id="options-box", classes="middle-box"):
                yield Static(" ⚙ Opciones", classes="title")
                yield Button("⬢ RAM: 2 GB", id="btn-ram", classes="option-btn")
                yield Button("⚡ JVM Args", id="btn-args", classes="option-btn")

        # Panel de jugadores (derecha)
        yield Static(" 👥 Jugadores: 0\n\n  Sin jugadores conectados\n  Esperando conexiones…", id="players-panel")
        yield Footer()

    def on_mount(self) -> None:
        self.set_interval(1.0, self.update_dashboard)
        # Mensaje de bienvenida en consola
        console = self.query_one("#console-log", RichLog)
        console.write("[dim]────────────────────────────────────────[/dim]")
        console.write("[bold #5DA130]  ⬢ MkServer TUI iniciado[/bold #5DA130] [dim]— by Spectrasonic[/dim]")
        console.write("[dim]  Usa [bold]F1[/bold] para iniciar el servidor  •  Escribe comandos abajo[/dim]")
        console.write("[dim]────────────────────────────────────────[/dim]")

    # ── Helpers visuales ───────────────────────────────────
    def make_bar(self, percent: float, width: int = 22) -> str:
        percent = min(max(percent, 0.0), 100.0)
        filled = int((percent / 100) * width)
        empty = width - filled
        if percent < 55:
            color = "#55ff55"
        elif percent < 80:
            color = "#ffaa00"
        else:
            color = "#ff5555"
        bar = f"[{color}]{'█' * filled}[/{color}][dim]{'░' * empty}[/dim]"
        return f"[dim]▕[/dim]{bar}[dim]▏[/dim]"

    def make_player_bar(self, percent: float, width: int = 14) -> str:
        percent = min(max(percent, 0.0), 100.0)
        filled = int((percent / 100) * width)
        empty = width - filled
        color = "#55ff55" if percent < 70 else "#ffaa00" if percent < 90 else "#ff5555"
        return f"[{color}]{'■' * filled}[/{color}][dim]{'□' * empty}[/dim]"

    def update_dashboard(self) -> None:
        sys_cpu = psutil.cpu_percent()
        sys_ram = psutil.virtual_memory()

        sys_cpu_bar = self.make_bar(sys_cpu)
        sys_ram_bar = self.make_bar(sys_ram.percent)

        # Iconos según estado del servidor
        status_icon = {
            "offline": "○",
            "starting": "◐",
            "running": "●",
            "paused": "◑",
            "stopping": "◓",
            "offline": "○",
        }.get(self.current_status, "○")

        status_color = {
            "offline": "#ff5555",
            "starting": "#55aaff",
            "running": "#55ff55",
            "paused": "#ffaa00",
            "stopping": "#ffaa55",
        }.get(self.current_status, "#ff5555")

        stats = f" [bold #5DA130]⬢ Sistema[/bold #5DA130]  CPU {sys_cpu_bar} [bold]{sys_cpu:4.1f}%[/bold]  [dim]│[/dim]  RAM {sys_ram_bar} [bold]{sys_ram.percent:4.1f}%[/bold]"

        if self.server_process and self.server_process.returncode is None and self.server_psutil:
            try:
                mem_mb = self.server_psutil.memory_info().rss / (1024 * 1024)
                proc_cpu = self.server_psutil.cpu_percent() / (psutil.cpu_count() or 1)
                ram_percent = min((mem_mb / (self.active_ram * 1024)) * 100, 100)

                proc_cpu_bar = self.make_bar(proc_cpu)
                proc_ram_bar = self.make_bar(ram_percent)

                stats += f"\n [bold {status_color}]{status_icon} Servidor[/bold {status_color}]  CPU {proc_cpu_bar} [bold]{proc_cpu:4.1f}%[/bold]  [dim]│[/dim]  RAM {proc_ram_bar} [bold]{mem_mb:4.0f} MB[/bold] [dim]/ {self.active_ram}GB[/dim]"
            except psutil.NoSuchProcess:
                stats += f"\n [bold {status_color}]{status_icon} Servidor[/bold {status_color}]  [dim]— offline[/dim]"
        else:
            stats += f"\n [bold {status_color}]{status_icon} Servidor[/bold {status_color}]  [dim]— offline  •  Presiona F1 para iniciar[/dim]"

        # Borde dinámico según estado
        hw = self.query_one("#hardware-panel", Static)
        hw.update(stats)
        # Cambiar titulo del borde según estado
        if self.current_status == "running":
            hw.border_title = "⬢ Sistema & Servidor — En línea"
        elif self.current_status == "paused":
            hw.border_title = "⬢ Sistema & Servidor — Pausado"
        elif self.current_status in ("starting", "stopping"):
            hw.border_title = "⬢ Sistema & Servidor — Transición"
        else:
            hw.border_title = "⬢ Sistema & Servidor — Offline"

        if self.server_start_time and self.server_process and self.server_process.returncode is None:
            elapsed = int(time.time() - self.server_start_time)
            hours, remainder = divmod(elapsed, 3600)
            minutes, seconds = divmod(remainder, 60)
            uptime_str = f"{hours:02d}:{minutes:02d}:{seconds:02d}"
        else:
            uptime_str = "00:00:00"

        self.query_one("#uptime-text", Static).update(uptime_str)

        # Actualizar etiqueta del boton RAM con valor actual
        try:
            ram_btn = self.query_one("#btn-ram", Button)
            ram_btn.label = f"⬢ RAM: {self.allocated_ram} GB"
        except Exception:
            pass

    def update_players_panel(self) -> None:
        panel = self.query_one("#players-panel", Static)
        count = len(self.online_players)

        if count == 0:
            content = f" [bold #FFD700]👥 Jugadores: {count}[/bold #FFD700]\n"
            content += f" [dim]─────────────────────[/dim]\n\n"
            content += f"  [dim]Sin jugadores[/dim]\n"
            content += f"  [dim]Esperando conexiones…[/dim]\n"
        else:
            # Barra de ocupación (max 20 por defecto, pero usamos conteo visual)
            bar = self.make_player_bar(min(count / 20 * 100, 100))
            content = f" [bold #FFD700]👥 Jugadores: {count}[/bold #FFD700]  {bar}\n"
            content += f" [dim]─────────────────────[/dim]\n"
            for player in sorted(self.online_players):
                # Punto verde = online
                content += f"  [bold #55ff55]●[/bold #55ff55] [white]{player}[/white]\n"
            content += f"\n [dim]{count} conectado(s)[/dim]"

        panel.update(content)
        # Border title dinámico
        panel.border_title = f"👥 Jugadores — {count} online"

    def reset_input(self) -> None:
        inp = self.query_one("#console-input", Input)
        inp.value = ""
        inp.placeholder = "▸ Escribe un comando y presiona Enter…"
        self.input_mode = "command"

    async def on_input_submitted(self, event: Input.Submitted) -> None:
        val = event.value.strip()
        console = self.query_one("#console-log", RichLog)
        if self.input_mode == "ram":
            if val.isdigit() and int(val) > 0:
                self.allocated_ram = int(val)
                console.write(f"[bold #FFD700]  ⬢ RAM actualizada → {val} GB[/bold #FFD700] [dim](reinicia con F1 para aplicar)[/dim]")
            elif val != "":
                console.write("[bold #ff5555]  ✘ Valor de RAM inválido. Cancelado.[/bold #ff5555]")
            else:
                console.write("[dim]  ─ Cancelado ─[/dim]")
            self.reset_input()
        elif self.input_mode == "args":
            self.jvm_args = val
            if val:
                console.write(f"[bold #FFD700]  ⬢ JVM Args actualizados[/bold #FFD700] [dim]→ {val}[/dim] [dim](reinicia para aplicar)[/dim]")
            else:
                console.write("[bold #FFD700]  ⬢ JVM Args limpiados.[/bold #FFD700] [dim](reinicia para aplicar)[/dim]")
            self.reset_input()
        elif self.input_mode == "command":
            if val:
                if self.server_process and self.server_process.returncode is None:
                    console.write(f"[bold white]▸ {val}[/bold white]")
                    self.server_process.stdin.write((val + "\n").encode("utf-8"))
                    await self.server_process.stdin.drain()
                else:
                    console.write("[bold #ff5555]  ✘ Servidor offline — inicia con F1 primero.[/bold #ff5555]")
            self.reset_input()

    async def action_change_ram(self) -> None:
        self.input_mode = "ram"
        inp = self.query_one("#console-input", Input)
        inp.placeholder = f"▸ RAM en GB (actual: {self.allocated_ram} GB) — Enter para confirmar…"
        inp.focus()
        self.query_one("#console-log", RichLog).write("\n[bold #FFD700]  ⬢ ¿Cuánta RAM asignar?[/bold #FFD700] [dim]Escribe un número en GB abajo y presiona Enter (vacío = cancelar)[/dim]")

    async def action_change_args(self) -> None:
        self.input_mode = "args"
        inp = self.query_one("#console-input", Input)
        inp.placeholder = "▸ JVM Args (vacío = limpiar) — Enter para confirmar…"
        inp.focus()
        self.query_one("#console-log", RichLog).write("\n[bold #FFD700]  ⚡ JVM Args extra[/bold #FFD700] [dim]Escribe los argumentos abajo y presiona Enter[/dim]")

    async def action_start_server(self) -> None:
        console = self.query_one("#console-log", RichLog)
        btn_start = self.query_one("#btn-start", Button)

        if self.server_process is not None and self.server_process.returncode is None:
            console.write("[bold #ffaa00]  ↻ Reiniciando servidor…[/bold #ffaa00]")
            await self.action_stop_server()
            await self.server_process.wait()

        self.update_status("Iniciando…", "starting")

        self.active_ram = self.allocated_ram

        cmd_list = ["java", f"-Xms{self.active_ram}G", f"-Xmx{self.active_ram}G"]
        if self.jvm_args:
            cmd_list.extend(shlex.split(self.jvm_args))
        cmd_list.extend(["-jar", "server.jar", "nogui"])

        cmd_str = " ".join(cmd_list)
        console.write(f"[dim]────────────────────────────────────────[/dim]")
        console.write(f"[bold #55CDF2]  ▶ Ejecutando:[/bold #55CDF2] [dim]{cmd_str}[/dim]")
        console.write(f"[dim]────────────────────────────────────────[/dim]")
        self.online_players.clear()
        self.update_players_panel()
        self.server_process = await asyncio.create_subprocess_exec(
            *cmd_list,
            stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
        )

        self.server_pid = self.server_process.pid
        self.server_start_time = time.time()

        try:
            self.server_psutil = psutil.Process(self.server_pid)
            self.server_psutil.cpu_percent()
        except psutil.NoSuchProcess:
            self.server_psutil = None

        now = datetime.now().strftime("%H:%M:%S")
        self.query_one("#uptime-sub", Static).update(f"Iniciado: {now}")

        btn_start.label = "↻ Reiniciar (F1)"
        self.update_status("En línea", "running")
        asyncio.create_task(self.read_console(console))

    async def read_console(self, console: RichLog) -> None:
        while True:
            line = await self.server_process.stdout.readline()
            if not line:
                break

            text = line.decode("utf-8", errors="replace").rstrip()
            rich_text = Text.from_ansi(text)
            console.write(rich_text)

            join_match = self.join_regex.search(text)
            if join_match:
                self.online_players.add(join_match.group(1))
                self.update_players_panel()
                self.update_status("En línea", "running")

            leave_match = self.leave_regex.search(text)
            if leave_match:
                player = leave_match.group(1)
                if player in self.online_players:
                    self.online_players.remove(player)
                self.update_players_panel()

            text_lower = text.lower()
            if "server empty for" in text_lower and "pausing" in text_lower:
                self.update_status("Pausado", "paused")
            elif "resuming server" in text_lower:
                self.update_status("En línea", "running")

        self.update_status("Offline", "offline")
        self.server_pid = None
        self.server_psutil = None
        self.server_start_time = None
        self.query_one("#uptime-sub", Static).update("Iniciado: --:--")

        self.online_players.clear()
        self.update_players_panel()

        self.query_one("#btn-start", Button).label = "▶ Start  (F1)"
        console.write("[bold #ff5555]  ■ Servidor detenido.[/bold #ff5555] [dim]Presiona F1 para iniciar de nuevo.[/dim]")

    async def action_stop_server(self) -> None:
        console = self.query_one("#console-log", RichLog)

        if self.server_process is None or self.server_process.returncode is not None:
            console.write("[bold #ffaa00]  ○ El servidor ya está offline.[/bold #ffaa00]")
            return
        console.write("[bold #55CDF2]  ■ Enviando 'stop'…[/bold #55CDF2]")
        self.update_status("Deteniendo…", "stopping")

        self.server_process.stdin.write(b"stop\n")
        await self.server_process.stdin.drain()

    async def action_test_player(self) -> None:
        console = self.query_one("#console-log", RichLog)

        if "FantasmaBot" not in self.online_players:
            fake_log = "[12:00:00] [Server thread/INFO]: FantasmaBot joined the game"
        else:
            fake_log = "[12:00:00] [Server thread/INFO]: FantasmaBot left the game"

        console.write(f"[bold #DAA520][Test][/bold #DAA520] {fake_log}")

        join_match = self.join_regex.search(fake_log)
        if join_match:
            self.online_players.add(join_match.group(1))
            self.update_status("En línea", "running")

        leave_match = self.leave_regex.search(fake_log)
        if leave_match:
            player = leave_match.group(1)
            if player in self.online_players:
                self.online_players.remove(player)

        self.update_players_panel()

    def update_status(self, text: str, color: str) -> None:
        self.current_status = color
        status = self.query_one("#status-text", Static)
        icon_map = {
            "offline": "○ Offline",
            "running": "● En línea",
            "paused": "◑ Pausado",
            "starting": "◐ Iniciando…",
            "stopping": "◓ Deteniendo…",
        }
        display = icon_map.get(color, text)
        # Mapear color a clase
        color_map = {
            "offline": "#ff5555",
            "running": "#55ff55",
            "paused": "#ffaa00",
            "starting": "#55aaff",
            "stopping": "#ffaa55",
        }
        c = color_map.get(color, "#ff5555")
        status.update(f"[{c}]{display}[/{c}]")
        # Actualizar borde del contenedor segun estado
        box = self.query_one("#status-box", Vertical)
        box.remove_class("status-running", "status-paused", "status-stopped")
        if color == "running":
            box.add_class("status-running")
            box.border_title = "● Estado — En línea"
        elif color == "paused":
            box.add_class("status-paused")
            box.border_title = "◑ Estado — Pausado"
        elif color in ("starting", "stopping"):
            box.border_title = f"◐ Estado — {text}"
        else:
            box.add_class("status-stopped")
            box.border_title = "○ Estado — Offline"

    async def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "btn-start":
            await self.action_start_server()
        elif event.button.id == "btn-stop":
            await self.action_stop_server()
        elif event.button.id == "btn-ram":
            await self.action_change_ram()
        elif event.button.id == "btn-args":
            await self.action_change_args()

    async def action_quit(self) -> None:
        if self.server_process is not None and self.server_process.returncode is None:
            console = self.query_one("#console-log", RichLog)
            self.update_status("Apagando…", "stopping")
            console.write("\n[bold #ff5555]  ⏳ Cerrando… apagando el servidor de forma segura[/bold #ff5555]")
            self.server_process.stdin.write(b"stop\n")
            await self.server_process.stdin.drain()
            await self.server_process.wait()
        self.exit()


if __name__ == "__main__":
    app = McManagerApp()
    app.run()
