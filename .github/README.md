# MK SERVER

Create a Minecraft server with the latest build of PaperMC or PurpurMC

### Before Starting

> if youre in macOS, run `brew install jq`

> if youre in Linux (Ubuntu/Debian), run `sudo apt install -y jq`

On macOS with Apple Silicon, answer `Y` after setup to open `adminpaneltui`,
then press `F1` to start Minecraft. To open the panel later, run
`./adminpaneltui` from the server directory. Use `./start.sh` for a direct
console launch or on other platforms.

### To install

```sh
sudo make install
```

### To run script

```sh
mkserver                 # interactivo: nombre, version, proyecto, gamemode y difficulty
mkserver MiServer        # con el nombre ya puesto
```

`server.properties` se crea con estos valores fijos y **sin preguntarlos**:
`max-players=10`, `view-distance=8`, `simulation-distance=4`,
`enable-command-block=true`, `allow-flight=true`, `allow-nether=true`,
`pvp=true`, `online-mode=true`, `white-list=false`, `hardcore=false`,
`spawn-monsters=true`, `spawn-npcs=true`, `spawn-animals=true` y el MOTD
`§fLocal Server - §6Testing`.

Solo se preguntan `gamemode`, `difficulty` y el MOTD (Enter acepta el valor por
defecto).

Sin preguntas (ideal para automatizar):

```sh
mkserver MiServer -y                                    # paper 1.21.8, todo por defecto
mkserver MiServer -m "Solo amigos"                      # solo pregunta gamemode/difficulty
mkserver MiServer -v 1.21.8 -t purpur                   # version y proyecto fijos
mkserver MiServer -y --max-players 30 --difficulty hard # afinar un valor
```

Mientras se crea, la barra de avance total (0% a 100%) ocupa **una sola linea**
al fondo y se actualiza ahi mismo con el spinner (`⠋⠙⠹…`); los mensajes y el `✔`
de cada paso se escriben encima y la barra vuelve a quedar debajo:

```text
  ✔ Server JAR
  ✔ EULA
  ✔ Icono del servidor
  Descargando plugins para 1.21.8:
    LuckPerms v5.5.95-bukkit (v5.5.95 (Bukkit))
    Skript 2.17.2 (Skript 2.17.2)
⠹ ▕██████████████░░░░░░░░░░▏ 57% Plugins (1.21.8)
```

y al terminar, esa misma linea queda en 100%:

```text
  ✔ Plugins
  ✔ Script de inicio (start.sh)
▕████████████████████████▏ 100% ✔ paper 1.21.8 creado en /ruta/MiServer
```

La etiqueta se recorta al ancho del terminal para que la barra no se parta en
dos lineas (si se parte, `\r` deja de servir y la barra se repetiria).

Sin terminal (salida a un archivo o pipe) no hay redibujado: una linea por paso
con su porcentaje y la barra solo al final:

```text
  ✔ [14%] Server JAR
  ✔ [57%] Configuraciones
  ✔ [100%] Script de inicio (start.sh)
▕████████████████████████▏ 100% ✔ paper 1.21.8 creado en /ruta/MiServer
```

### Options

| Flag | Description |
| --- | --- |
| `-m, --motd <text>` | MOTD; default `§fLocal Server - §6Testing` |
| `-v, --version <ver>` | Minecraft version, e.g. `1.21.8` |
| `-t, --type <project>` | `paper` or `purpur` |
| `--max-players <n>` | Overrides `max-players` (default 10) |
| `--view <n>` / `--sim <n>` | Overrides `view-distance` (8) / `simulation-distance` (4) |
| `--gamemode <mode>` | `survival`, `creative`, `adventure`, `spectator` (default `survival`) |
| `--difficulty <level>` | `peaceful`, `easy`, `normal`, `hard` (default `normal`) |
| `--online-mode <bool>` | `true` or `false` (default `true`) |
| `--port <n>` | `server-port`; rcon uses port + 10 |
| `-y, --yes` | Accept every default, ask nothing |
| `-h, --help` | Show the help |

`server.properties` is only written when it does not exist yet, so re-running
the script never overwrites your configuration.

---

<p align='right'><img src='https://raw.githubusercontent.com/spectrasonic117/spectrasonic117/main/assets/dev.svg' width='25'> with <img src='https://raw.githubusercontent.com/spectrasonic117/spectrasonic117/main/assets/heart.svg' width='20'> by <strong>Spectrasonic</strong></p>
