#!/bin/bash

# Este scrpt crea un servidor de Minecraft con la ultima build de Papermc

# tput falla (y ensucia la salida) cuando no hay TERM o no hay terminal
function _tput { tput "$@" 2>/dev/null || true; }

# Solo limpia si hay terminal: en un pipe o un archivo no hay nada que limpiar
function clear_screen {
	if [[ -t 1 ]]; then
		clear 2>/dev/null || true
	fi
}

# Dejar el cursor visible aunque el script se corte (solo si hay terminal)
trap 'if [ -t 1 ]; then if [[ -n "$PROGRESS_ACTIVE" ]]; then printf "\n"; PROGRESS_ACTIVE=""; fi; _tput cnorm; fi' INT TERM EXIT

# Aviso si falta una dependencia antes de empezar a descargar nada
for bin in curl jq; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Falta ${bin}. Instalalo y vuelve a ejecutar (brew install ${bin} / sudo apt install -y ${bin})." >&2
        exit 1
    fi
done

# === Colors (base 16) ===
BLACK="$(_tput setaf 0)"
RED="$(_tput setaf 1)"
GREEN="$(_tput setaf 2)"
YELLOW="$(_tput setaf 3)"
BLUE="$(_tput setaf 4)"
MAGENTA="$(_tput setaf 5)"
CYAN="$(_tput setaf 6)"
WHITE="$(_tput setaf 7)"
RES="$(_tput sgr 0)"
BOLD="$(_tput bold)"
DIM="$(_tput dim 2>/dev/null || true)"
UNDERLINE="$(_tput smul)"
ITALIC="$(_tput sitm)"
INVERT="$(_tput smso)"

BBLACK="$(_tput setab 0)"
BRED="$(_tput setab 1)"
BGREEN="$(_tput setab 2)"
BYELLOW="$(_tput setab 3)"
BBLUE="$(_tput setab 4)"
BMAGENTA="$(_tput setab 5)"
BCYAN="$(_tput setab 6)"
BWHITE="$(_tput setab 7)"
BRES="$(_tput sgr 0)"

# --- Paleta Minecraft extendida (TrueColor si el terminal lo soporta) ---
# Se usan secuencias 24-bit directas; en terminales 256 col fallback a los 16 basicos
if [[ "$COLORTERM" == *truecolor* || "$COLORTERM" == *24bit* ]]; then
    MC_GRASS=$'\033[38;2;93;161;48m'      # #5DA130 verde cesped
    MC_GRASS_DARK=$'\033[38;2;62;112;32m'
    MC_DIRT=$'\033[38;2;134;92;43m'       # #865C2B tierra
    MC_STONE=$'\033[38;2;160;160;160m'    # piedra
    MC_GOLD=$'\033[38;2;255;215;0m'       # oro
    MC_GOLD_DARK=$'\033[38;2;218;165;32m'
    MC_AQUA=$'\033[38;2;85;205;252m'
    MC_EMERALD=$'\033[38;2;23;213;103m'
    MC_PURPUR=$'\033[38;2;170;0;255m'
    MC_PAPER=$'\033[38;2;100;149;237m'
    MC_DIM=$'\033[38;2;120;120;120m'
    MC_WHITE=$'\033[38;2;235;235;235m'
    BG_GRASS=$'\033[48;2;93;161;48m'
    BG_DIRT=$'\033[48;2;134;92;43m'
else
    MC_GRASS="$GREEN"
    MC_GRASS_DARK="$GREEN"
    MC_DIRT="$YELLOW"
    MC_STONE="$WHITE"
    MC_GOLD="$YELLOW"
    MC_GOLD_DARK="$YELLOW"
    MC_AQUA="$CYAN"
    MC_EMERALD="$GREEN"
    MC_PURPUR="$MAGENTA"
    MC_PAPER="$BLUE"
    MC_DIM="$WHITE"
    MC_WHITE="$WHITE"
    BG_GRASS="$BGREEN"
    BG_DIRT="$BYELLOW"
fi

# Iconos con fallback ASCII si no hay Nerd Font / UTF-8 bien soportado
ICON_CHECK="✔"
ICON_CROSS="✘"
ICON_ARROW="▶"
ICON_DOT="◆"
ICON_SPARK="✦"
ICON_BOX="⬢"
ICON_DOWN="⬇"
ICON_GEAR="⚙"
ICON_CUBE="⬡"
ICON_STAR="★"

# --- Progreso general ---
# UNA sola barra de 0% a 100% para toda la creacion del servidor. Vive siempre
# en la ultima linea y se actualiza ahi mismo (\r): no se imprime de nuevo en
# cada paso. Los mensajes y los ✔ se escriben encima y la barra queda debajo.
PROGRESS_TOTAL=7
PROGRESS_STEP=0
PROGRESS_LABEL=""
PROGRESS_WIDTH=18
PROGRESS_LABEL_MAX=20
PROGRESS_TTY=""
PROGRESS_ACTIVE=""
if [[ -t 1 ]]; then
	PROGRESS_TTY="yes"
fi
SPIN_FRAMES=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
SPIN_POS=0
# Icono por paso (compatible bash 3.2: funcion en lugar de associative array)
function step_icon {
    case "$1" in
        "Server JAR")        printf "📦" ;;
        "EULA")              printf "📜" ;;
        "Icono")             printf "🖼" ;;
        "Configuraciones")   printf "⚙" ;;
        "server.properties") printf "📝" ;;
        "Plugins")           printf "🔌" ;;
        "start.sh")          printf "🚀" ;;
        *)                   printf "⬢" ;;
    esac
}

# Ancho real del terminal. Primero se pregunta al terminal por ioctl (stty), que
# es el tamano verdadero; tput cols hace caso a la variable COLUMNS, que puede
# estar vieja si la ventana cambio de tamano (y con ese valor la barra se parte
# en dos renglones, \r deja de volver al inicio y la barra se imprime una y otra
# vez). Si no se puede preguntar, se usa COLUMNS como ultimo recurso.
function progress_cols {
	local cols=""

	if [[ -t 1 ]]; then
		cols="$(stty size 2>/dev/null < /dev/tty | cut -d' ' -f2)"
		if [[ ! "$cols" =~ ^[0-9]+$ ]]; then
			cols="$(env -u COLUMNS -u LINES tput cols 2>/dev/null)"
		fi
	fi
	if [[ ! "$cols" =~ ^[0-9]+$ ]]; then
		cols="${COLUMNS:-}"
	fi
	if [[ ! "$cols" =~ ^[0-9]+$ ]]; then
		cols=80
	fi

	# Un margen para no escribir en el borde, y tope de 50 columnas
	cols=$((cols - 1))
	if [ $cols -gt 50 ]; then
		cols=50
	fi
	if [ $cols -lt 34 ]; then
		cols=34
	fi
	printf '%s' "$cols"
}

PROGRESS_COLS="$(progress_cols)"

# Barra unicode con gradiente segun avance + icono de paso
function progress_bar {
	local pct=$((PROGRESS_STEP * 100 / PROGRESS_TOTAL))
	local lleno=$((pct * PROGRESS_WIDTH / 100))
	local barra=""
	local i=0
	local col="$MC_EMERALD"
	if   (( pct < 30 )); then col="$MC_AQUA"
	elif (( pct < 70 )); then col="$YELLOW"
	elif (( pct < 100 )); then col="$MC_GOLD"
	else col="$MC_EMERALD"
	fi
	while [ $i -lt $PROGRESS_WIDTH ]; do
		if [ $i -lt $lleno ]; then
			barra="${barra}█"
		else
			barra="${barra}░"
		fi
		i=$((i + 1))
	done
	# Contador de pasos vistoso:  ● 3/7
	printf '%s' "${MC_DIM}▕${col}${barra}${MC_DIM}▏${RES} ${BOLD}${col}${pct}%${RES}${MC_DIM} ${PROGRESS_STEP}/${PROGRESS_TOTAL}${RES}"
}

# Recorta la etiqueta al ancho del terminal: si la barra se parte en dos lineas,
# \r ya no vuelve al inicio de la barra y se imprime una y otra vez
function progress_fit {
	local etiqueta="$1"
	local ancho=$((PROGRESS_COLS - PROGRESS_WIDTH - 10))

	if [ $ancho -gt $PROGRESS_LABEL_MAX ]; then
		ancho=$PROGRESS_LABEL_MAX
	fi
	if [ $ancho -lt 8 ]; then
		ancho=8
	fi
	if [ ${#etiqueta} -gt $ancho ]; then
		etiqueta="${etiqueta:0:$((ancho - 1))}…"
	fi
	printf '%s' "$etiqueta"
}

# La barra se dibuja siempre en la misma linea (la ultima): \r vuelve al inicio
# y \033[K borra lo anterior; nunca lleva salto de linea mientras se trabaja
function progress_draw {
	if [[ -z "$PROGRESS_TTY" ]]; then
		return 0
	fi
	local icon="$(step_icon "$PROGRESS_LABEL")"
	if [[ -n "$PROGRESS_LABEL" ]]; then
		printf "\r\033[K%s %s ${MC_DIM}▸${RES} %s %s" "${SPIN_FRAMES[$SPIN_POS]}" "$(progress_bar)" "$icon" "$(progress_fit "$PROGRESS_LABEL")"
	else
		printf '\r\033[K%s' "$(progress_bar)"
	fi
	PROGRESS_ACTIVE="yes"
}

# Escribe un mensaje encima de la barra; la barra sigue siendo la ultima linea
function log_msg {
	if [[ -z "$PROGRESS_TTY" ]]; then
		printf '%s\n' "$*"
		return 0
	fi
	if [[ -n "$PROGRESS_ACTIVE" ]]; then
		printf '\r\033[K'
	fi
	printf '%s\n' "$*"
	progress_draw
}

# Banner: el arte original coloreado por capas (cesped/tierra/piedra) dentro de un marco
function print_banner {
	if [[ -n "$PROGRESS_TTY" ]]; then
		printf "${MC_DIM}  ╭──────────────────────────╮${RES}\n"
		printf "${MC_GRASS}  │  ⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_GRASS}  │  ⣿⣿⣿⣿⠛⠛⠛⠛⠛⢿⣿⣿⣿⣿⡟⠛⠛⠛⠛⠛⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_GRASS}  │  ⣿⣿⣿⣿⠀⠀⠀⠀⠀⢸⣿⣿⣿⣿⡇⠀⠀⠀⠀⠀⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_DIRT}  │  ⣿⣿⣿⣿⠀⠀⠀⠀⠀⢸⣿⣿⣿⣿⡇⠀⠀⠀⠀⠀⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_DIRT}  │  ⣿⣿⣿⣿⣶⣶⣶⣶⣶⠈⠉⠉⠉⠉⠁⣶⣶⣶⣶⣶⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⡟⠛⠛⠀⠀⠀⠀⠀⠀⠛⠛⢻⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⡇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢸⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⡇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢸⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⡇⠀⠀⢰⣶⣶⣶⣶⡆⠀⠀⢸⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⣇⣀⣀⣼⣿⣿⣿⣿⣇⣀⣀⣸⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_STONE}  │  ⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿⣿  │${RES}\n"
		printf "${MC_DIM}  ╰──────────────────────────╯${RES}\n"
		printf "  ${BOLD}${MC_GOLD}${ICON_SPARK} MkServer${RES} ${MC_WHITE}by Spectrasonic${RES} ${MC_GOLD}${ICON_SPARK}${RES}\n"
		printf "  ${MC_DIM}Crea tu servidor de Minecraft en segundos${RES}\n\n"
	else
		printf "MkServer by Spectrasonic\n\n"
	fi
}

# Arranca un paso: solo cambia la etiqueta de la misma barra
function step_begin {
	PROGRESS_LABEL="$1"
	if [[ -n "$PROGRESS_TTY" ]]; then
		progress_draw
	fi
}

# Cierra un paso: lo marca con ✔ encima de la barra y sube el porcentaje.
# Sin terminal no hay barra en movimiento: una linea por paso y nada mas.
function step_end {
	PROGRESS_STEP=$((PROGRESS_STEP + 1))
	local etiqueta="${1:-$PROGRESS_LABEL}"
	local pct=$((PROGRESS_STEP * 100 / PROGRESS_TOTAL))
	local icon="$(step_icon "$etiqueta")"

	PROGRESS_LABEL=""
	if [[ -z "$PROGRESS_TTY" ]]; then
		printf '  ✔ [%s%%] %s %s\n' "$pct" "$icon" "$etiqueta"
	else
		log_msg "  ${MC_EMERALD}${ICON_CHECK}${RES} ${MC_DIM}${icon}${RES} ${BOLD}${etiqueta}${RES} ${MC_DIM}(${pct}%)${RES}"
	fi
}

# Fin: la barra que ya esta en pantalla pasa a 100% y se cierra con un salto
function progress_done {
	PROGRESS_STEP=$PROGRESS_TOTAL
	local etiqueta="${1:-Servidor listo}"

	if [[ -z "$PROGRESS_TTY" ]]; then
		printf '%s ✔ %s\n' "$(progress_bar)" "$etiqueta"
	else
		printf "\r\033[K%s ${MC_EMERALD}${ICON_CHECK}${RES} ${BOLD}${MC_GOLD}%s${RES}\n" "$(progress_bar)" "$etiqueta"
	fi
	PROGRESS_LABEL=""
	PROGRESS_ACTIVE=""
	# Mensaje final vistoso con caja si hay TTY
	if [[ -n "$PROGRESS_TTY" ]]; then
		printf "\n${MC_DIM}  ╭─${RES} ${MC_EMERALD}${ICON_STAR}${RES} ${BOLD}¡Servidor listo!${RES}\n"
		printf "${MC_DIM}  │  Arranca con ${RES}${BOLD}${MC_GOLD}./start.sh${RES}${MC_DIM} o ${RES}${BOLD}python3 server_TUI.py${RES}\n"
		printf "${MC_DIM}  ╰──────────────────────────────────${RES}\n"
	fi
}

# Ejecuta un comando mientras el spinner gira. Su salida se guarda y se muestra
# al terminar, para no romper la linea de la barra.
function spin_run {
	local log_file=""

	if [[ -z "$PROGRESS_TTY" ]]; then
		"$@"
		return $?
	fi

	log_file="$(mktemp "${TMPDIR:-/tmp}/mkserver.XXXXXX" 2>/dev/null)" || log_file=""
	if [[ -z "$log_file" ]]; then
		"$@"
		return $?
	fi

	"$@" > "$log_file" 2>&1 &
	local pid=$!
	while kill -0 "$pid" 2>/dev/null; do
		SPIN_POS=$(( (SPIN_POS + 1) % 10 ))
		progress_draw
		sleep 0.1
	done
	wait "$pid"
	local rc=$?

	local linea=""
	while IFS= read -r linea; do
		log_msg "$linea"
	done < "$log_file"
	rm -f "$log_file"
	return $rc
}

function _select_icon_for {
    local v="$1"
    case "$v" in
        paper) echo "📄" ;;
        purpur) echo "💜" ;;
        survival) echo "⛏" ;;
        creative) echo "🎨" ;;
        adventure) echo "🗺" ;;
        spectator) echo "👁" ;;
        peaceful|easy|normal|hard) echo "⚔" ;;
        1.20.*|1.21.*|26.*) echo "⬢" ;;
        *) echo "◆" ;;
    esac
}

function select_option {
    # Optional prompt displayed above options (set SELECT_PROMPT before calling)
    local prompt="${SELECT_PROMPT:-}"
    # SELECT_DEFAULT (indice) deja el cursor en la opcion por defecto
    local selected="${SELECT_DEFAULT:-0}"
    local options=("$@")
    local num_options=${#options[@]}
    local key

    # Sin terminal (pipe, CI) se numera: nada de secuencias de escape infinitas
    if [[ ! -t 0 ]]; then
        echo "${YELLOW}Use el numero de la opcion:${RES}" >&2
        local i=0
        if [[ -n "$prompt" ]]; then
            echo -e "$prompt" >&2
        fi
        for i in "${!options[@]}"; do
            echo "  $((i + 1))) ${options[$i]}" >&2
        done
        read -r key
        [[ "$key" =~ ^[0-9]+$ ]] || key=$((selected + 1))
        if [[ $key -lt 1 || $key -gt $num_options ]]; then key=$((selected + 1)); fi
        unset SELECT_PROMPT
        unset SELECT_DEFAULT
        return $((key - 1))
    fi

    # Ocultar cursor; el trap global (arriba) lo restaura al salir
    _tput civis

    while true; do
        # Limpiar pantalla y mostrar opciones en caja vistosa
        clear_screen
        # Encabezado: solo borde izquierdo, el texto del prompt es de ancho variable
        printf "${MC_DIM}  ╭─${RES} ${BOLD}${MC_GOLD}${ICON_SPARK}${RES} "
        if [[ -n "$prompt" ]]; then
            printf "%b\n" "$prompt"
        else
            printf "${BOLD}Selecciona una opcion${RES}\n"
        fi
        printf "${MC_DIM}  │  Usa ${RES}${BOLD}↑/↓${RES}${MC_DIM} para navegar, ${RES}${BOLD}${MC_EMERALD}Enter${RES}${MC_DIM} para seleccionar${RES}\n"
        printf "${MC_DIM}  ╰──────────────────────────────────────────${RES}\n"
        echo
        for i in "${!options[@]}"; do
            local icon
            icon="$(_select_icon_for "${options[$i]}")"
            if [[ $i -eq $selected ]]; then
                printf "  ${MC_EMERALD}${ICON_ARROW}${RES} ${BGREEN}${BLACK}${BOLD} ${icon} %-22s ${RES}\n" "${options[$i]}"
            else
                printf "    ${MC_DIM} ${icon} %-22s${RES}\n" "${options[$i]}"
            fi
        done
        echo
        printf "  ${MC_DIM}${ICON_DOT} %s/%s${RES}\n" "$((selected + 1))" "$num_options"

        # Leer entrada del teclado. Con -n3 a secas, Enter no bastaba y las
        # flechas (ESC + 2 bytes) dejaban el cursor esperando.
        key=""
        IFS= read -rsn1 key
        if [[ "$key" == $'\x1b' ]]; then
            # Secuencia de flecha: ESC [ A/B
            local resto=""
            IFS= read -rsn2 resto
            key="$key$resto"
        fi

        case "$key" in
            $'\x1b[A'|k)  # Flecha arriba
                ((selected--))
                ;;
            $'\x1b[B'|j)  # Flecha abajo
                ((selected++))
                ;;
            "")  # Enter
                break
                ;;
        esac

        # Mantener selección dentro de límites
        if [[ $selected -lt 0 ]]; then selected=$((num_options - 1)); fi
        if [[ $selected -ge $num_options ]]; then selected=0; fi
    done

    # Restaurar cursor
    _tput cnorm
    # Animacion de confirmacion breve
    printf "  ${MC_EMERALD}${ICON_CHECK} ${BOLD}%s${RES} ${MC_DIM}seleccionado${RES}\n" "${options[$selected]}"
    sleep 0.15
    # Clear prompt for next usage
    unset SELECT_PROMPT
    unset SELECT_DEFAULT
    return $selected
}

# Pregunta con valor por defecto y lo deja en la variable cuyo nombre recibe.
# Con read -p el prompt se escribe en la salida normal: sucio si se redirige.
function ask_default {
    local texto="$1"
    local var="$2"
    local default="$3"
    local entrada
    if [[ -n "$PROGRESS_TTY" ]]; then
        printf "\n${MC_DIM}  ╭─${RES} ${BOLD}%s${RES}\n" "$texto" >&2
        printf "${MC_DIM}  │  Enter = ${RES}${BOLD}${MC_GOLD}%s${RES}\n" "$default" >&2
        printf "${MC_DIM}  ╰─${RES}${MC_EMERALD}▸${RES} " >&2
    else
        printf '%s' "${GREEN}${texto}${RES}" >&2
    fi
    read -r entrada
    if [[ -z "$entrada" ]]; then
        entrada="$default"
    fi
    if [[ -n "$PROGRESS_TTY" && "$entrada" != "$default" ]]; then
        printf "  ${MC_DIM}→ ${MC_GOLD}%s${RES}\n" "$entrada" >&2
    fi
    printf -v "$var" '%s' "$entrada"
}

# Pregunta un entero dentro de un rango: re-pregunta si no es valido
function ask_int {
    local texto="$1"
    local var="$2"
    local default="$3"
    local min="$4"
    local max="$5"
    local actual
    while true; do
        ask_default "${texto} [${default}]: " "$var" "$default"
        actual="${!var}"
        if [[ "$actual" =~ ^[0-9]+$ ]] && [[ $actual -ge $min && $actual -le $max ]]; then
            return 0
        fi
        if [[ -n "$PROGRESS_TTY" ]]; then
            printf "  ${RED}${ICON_CROSS} Debe ser un número entre ${min} y ${max}.${RES}\n" >&2
        else
            echo "${RED}Debe ser un numero entre ${min} y ${max}.${RES}" >&2
        fi
    done
}

function usage {
    cat <<EOF
${BOLD}MkServer${RES} ${MC_DIM}— Crea servidores Minecraft en segundos${RES}
${MC_DIM}────────────────────────────────────────────────${RES}
${BOLD}Uso:${RES} mkserver [NombreServidor] [opciones]

  ${MC_GOLD}-m, --motd <texto>${RES}        MOTD del servidor (default: §fLocal Server - §6Testing)
  ${MC_GOLD}-v, --version <version>${RES}   Versión Minecraft, ej. 1.21.8 (default: menú)
  ${MC_GOLD}-t, --type <paper|purpur>${RES} Proyecto del servidor (default: menú)
      ${MC_GOLD}--max-players <n>${RES}     max-players (default 10)
      ${MC_GOLD}--view <n>${RES}            view-distance (default 8)
      ${MC_GOLD}--sim <n>${RES}             simulation-distance (default 4)
      ${MC_GOLD}--gamemode <modo>${RES}     survival | creative | adventure | spectator
      ${MC_GOLD}--difficulty <nivel>${RES}  peaceful | easy | normal | hard
      ${MC_GOLD}--online-mode <bool>${RES}  true | false (default true)
      ${MC_GOLD}--port <n>${RES}            server-port (default 25565)
  ${MC_GOLD}-y, --yes${RES}                 No preguntar nada: usa valores por defecto
  ${MC_GOLD}-h, --help${RES}                Muestra esta ayuda

${BOLD}Ejemplos:${RES}
  ${MC_DIM}\$${RES} mkserver MiServer
  ${MC_DIM}\$${RES} mkserver MiServer -y
  ${MC_DIM}\$${RES} mkserver MiServer -m "Mi servidor" -v 1.21.8 -t paper --gamemode creative
EOF
}

# --- server.properties ---
# Valores fijos: ya no se preguntan (los flags pueden sobrescribirlos).
# Solo gamemode y difficulty se preguntan.
MXPLAYERS="10"
VIEWDISTANCE="8"
SIMDISTANCE="4"
ENABLECB="true"
HARDCORE="false"
SPAWNMONSTERS="true"
SPAWNNPCS="true"
SPAWNANIMALS="true"
PVP="true"
ALLOWFLIGHT="true"
ALLOWNETHER="true"
ONLINEMODE="true"
WHITELIST="false"
MOTD_DEFAULT="§fLocal Server - §6Testing"

# Validadores: reciben la etiqueta (para el mensaje) y el valor, y solo comprueban.
# No asignan nada: la etiqueta lleva guiones (max-players) y no es un nombre valido.

function check_bool {
	local etiqueta="$1"
	local valor="$2"

	[[ -z "$valor" ]] && return 0
	if [[ "$valor" != "true" && "$valor" != "false" ]]; then
		echo "${RED}${etiqueta} debe ser true o false (recibido: ${valor})${RES}" >&2
		exit 1
	fi
	return 0
}

function check_int {
	local etiqueta="$1"
	local valor="$2"
	local min="$3"
	local max="$4"

	[[ -z "$valor" ]] && return 0
	if [[ ! "$valor" =~ ^[0-9]+$ ]] || [[ $valor -lt $min || $valor -gt $max ]]; then
		echo "${RED}${etiqueta} debe ser un numero entre ${min} y ${max} (recibido: ${valor})${RES}" >&2
		exit 1
	fi
	return 0
}

function check_enum {
	local etiqueta="$1"
	local valor="$2"
	shift 2

	[[ -z "$valor" ]] && return 0
	local opcion
	for opcion in "$@"; do
		if [[ "$opcion" == "$valor" ]]; then
			return 0
		fi
	done
	echo "${RED}${etiqueta} debe ser uno de: $* (recibido: ${valor})${RES}" >&2
	exit 1
}

# Lee el valor de una opcion y falla claro si falta
function need_value {
    if [[ $# -lt 2 || -z "$2" ]]; then
        echo "${RED}La opcion $1 necesita un valor.${RES}" >&2
        usage >&2
        exit 1
    fi
}

INIT_RAM="128M"
MAX_RAM="4G"
SERVER_PORT="25565"

MOTD_ARG=""
VERSION_ARG=""
TYPE_ARG=""
ASSUME_YES=""
OPT_MAXPLAYERS=""
OPT_VIEW=""
OPT_SIM=""
OPT_GAMEMODE=""
OPT_DIFFICULTY=""
OPT_ONLINEMODE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -m|--motd)       need_value "$1" "$2"; MOTD_ARG="$2"; shift 2 ;;
        -v|--version)    need_value "$1" "$2"; VERSION_ARG="$2"; shift 2 ;;
        -t|--type)       need_value "$1" "$2"; TYPE_ARG="$2"; shift 2 ;;
        --max-players)   need_value "$1" "$2"; OPT_MAXPLAYERS="$2"; shift 2 ;;
        --view)          need_value "$1" "$2"; OPT_VIEW="$2"; shift 2 ;;
        --sim)           need_value "$1" "$2"; OPT_SIM="$2"; shift 2 ;;
        --gamemode)      need_value "$1" "$2"; OPT_GAMEMODE="$2"; shift 2 ;;
        --difficulty)    need_value "$1" "$2"; OPT_DIFFICULTY="$2"; shift 2 ;;
        --online-mode)   need_value "$1" "$2"; OPT_ONLINEMODE="$2"; shift 2 ;;
        --port)          need_value "$1" "$2"; SERVER_PORT="$2"; shift 2 ;;
        -y|--yes)        ASSUME_YES="yes"; shift ;;
        -h|--help)       usage; exit 0 ;;
        -*)              echo "${RED}Opcion desconocida: $1${RES}" >&2; usage >&2; exit 1 ;;
        *)               FOLDER_NAME="$1"; shift ;;
    esac
done

# Validar los flags antes de crear nada: un valor malo no debe dejar una carpeta a medias
check_int  "--max-players" "$OPT_MAXPLAYERS" 1 1000
check_int  "--view"        "$OPT_VIEW" 3 32
check_int  "--sim"         "$OPT_SIM" 3 32
check_int  "--port"        "$SERVER_PORT" 1 65525
check_enum "--gamemode"    "$OPT_GAMEMODE" survival creative adventure spectator
check_enum "--difficulty"  "$OPT_DIFFICULTY" peaceful easy normal hard
check_bool "--online-mode" "$OPT_ONLINEMODE"

print_banner

# Subtitulo vistoso con caja
if [[ -n "$PROGRESS_TTY" ]]; then
    printf "  ${MC_EMERALD}${ICON_SPARK}${RES} ${BOLD}Generando servidor de ${MC_GOLD}Minecraft${RES} ${BOLD}con Plugins${RES}\n"
else
    echo "${GREEN}Generando servidor de ${MAGENTA}Minecraft con Plugins${RES}"
fi

if [ -n "${FOLDER_NAME}" ]; then
    if [[ -n "$PROGRESS_TTY" ]]; then
        printf "  ${MC_DIM}Nombre del servidor:${RES} ${BOLD}${MC_GOLD}${FOLDER_NAME}${RES}\n"
    else
        echo "${GREEN}Nombre del Servidor: ${BOLD}${FOLDER_NAME}${RES}"
    fi
else
    ask_default "${BOLD}Nombre del Servidor: " FOLDER_NAME "MinecraftServer"
fi

# Limpiar el nombre antes de comprobar si existe (admite rutas con barra final)
FOLDER_NAME="${FOLDER_NAME%/}"
FOLDER_NAME="${FOLDER_NAME##*/}"
if [ -z "${FOLDER_NAME}" ]; then
	echo "${RED}Nombre de servidor no valido.${RES}"
	exit 1
fi

if [ -e "${FOLDER_NAME}" ]; then
	if [ ! -d "${FOLDER_NAME}" ]; then
		echo "${RED}${FOLDER_NAME} existe y no es un directorio.${RES}"
		exit 1
	fi

	echo "${YELLOW}El directorio ya existe, se reutiliza.${RES}"
	if [ -f "${FOLDER_NAME}/server.info" ]; then
		source "${FOLDER_NAME}/server.info"
		# Los flags mandan sobre lo guardado
		MINECRAFT_VERSION="${VERSION_ARG:-$VERSION}"
		PROJECT="${TYPE_ARG:-$TYPE}"
	else
		echo "${RED}No se pudo determinar la versión y tipo del servidor.${RES}"
		echo "${RED}Cree un archivo ${FOLDER_NAME}/server.info con VERSION y TYPE.${RES}"
		exit 1
	fi
else
	mkdir "${FOLDER_NAME}" || { echo "${RED}No se pudo crear ${FOLDER_NAME}.${RES}"; exit 1; }

	# Versión: --version, -y o menú
	MINECRAFT_VERSION="$VERSION_ARG"
	if [ -z "${MINECRAFT_VERSION}" ]; then
		if [ -n "${ASSUME_YES}" ]; then
			MINECRAFT_VERSION="1.21.8"
		else
			SELECT_PROMPT="${GREEN}Select Minecraft Version:${RES}"
			options=("1.20.1" "1.20.4" "1.21.1" "1.21.4" "1.21.8" "1.21.10" "1.21.11" "26.1.2" "26.2" "26.3")
			select_option "${options[@]}"
			MINECRAFT_VERSION="${options[$?]}"
			clear_screen
		fi
	fi

	# Tipo: --type, -y o menú
	PROJECT="$TYPE_ARG"
	if [ -z "${PROJECT}" ]; then
		if [ -n "${ASSUME_YES}" ]; then
			PROJECT="paper"
		else
			SELECT_PROMPT="${GREEN}Select Server Project:${RES}"
			options=("paper" "purpur")
			select_option "${options[@]}"
			PROJECT="${options[$?]}"
			clear_screen
		fi
	fi

	# Guardar información del servidor para futuras actualizaciones
	echo "VERSION=${MINECRAFT_VERSION}" > "${FOLDER_NAME}/server.info"
	echo "TYPE=${PROJECT}" >> "${FOLDER_NAME}/server.info"
fi

# Validar el proyecto también al reutilizar una carpeta
case $PROJECT in
	"paper")
		if [[ -n "$PROGRESS_TTY" ]]; then
			printf "${MC_DIM}  ▌${RES} ${MC_PAPER}${BOLD}PaperMC${RES} ${MC_DIM}•${RES} ${MC_GOLD}${MINECRAFT_VERSION}${RES}\n"
		else
			echo "${BLUE}PaperMC Selected (${MINECRAFT_VERSION})${RES}"
		fi
		;;
	"purpur")
		if [[ -n "$PROGRESS_TTY" ]]; then
			printf "${MC_DIM}  ▌${RES} ${MC_PURPUR}${BOLD}PurpurMC${RES} ${MC_DIM}•${RES} ${MC_GOLD}${MINECRAFT_VERSION}${RES}\n"
		else
			echo "${MAGENTA}PurpurMC Selected (${MINECRAFT_VERSION})${RES}"
		fi
		;;
	*)
		echo "${RED}Proyecto no soportado: ${PROJECT} (use paper o purpur)${RES}"
		exit 1
		;;
esac

USER_AGENT="mkserver/1.0.0 (contact@me.com)"

cd "${FOLDER_NAME}" || exit 1

# Resolve the latest build download URL for the selected project/version.
# Runs on every execution (new folder or re-run) so updates always work.
get_server_jar_url() {
	local project="$1"
	local version="$2"
	local jar_url=""

	if [[ "$project" == "paper" ]]; then
		# PaperMC Fill API: pick the newest STABLE build
		local builds_response
		builds_response=$(curl -s -H "User-Agent: $USER_AGENT" "https://fill.papermc.io/v3/projects/paper/versions/${version}/builds")
		jar_url=$(echo "$builds_response" | jq -r '[.[] | select(.channel == "STABLE")] | sort_by(-.id) | .[0].downloads."server:default".url // empty' 2>/dev/null)
	elif [[ "$project" == "purpur" ]]; then
		# PurpurMC API: resolve the latest build, then use the documented download endpoint
		local latest_response
		latest_response=$(curl -s "https://api.purpurmc.org/v2/purpur/${version}/latest")
		local build
		build=$(echo "$latest_response" | jq -r '.build // empty' 2>/dev/null)
		if [[ -n "$build" ]]; then
			jar_url="https://api.purpurmc.org/v2/purpur/${version}/${build}/download"
		fi
	fi

	if [[ -z "$jar_url" ]]; then
		echo "${RED}No se encontro una build estable de ${project} para la version ${version}${RES}" >&2
		return 1
	fi
	echo "$jar_url"
}

# Descarga atómica: si falla, borra el archivo parcial (un jar cortado rompía el servidor)
function fetch_file {
	local url="$1"
	local destino="$2"

	if curl -fsSL -o "${destino}.tmp" "$url"; then
		mv "${destino}.tmp" "${destino}"
		return 0
	fi
	rm -f "${destino}.tmp"
	echo "${RED}No se pudo descargar ${destino}${RES}" >&2
	return 1
}

# Una jar truncada deja el servidor inservible: valida el zip antes de darlo por bueno
function jar_valido {
	[[ -f "$1" ]] && [[ -s "$1" ]] && head -c 2 "$1" | grep -q 'PK'
}

RCON_PASSWORD=""

# Descarga el server.jar mientras gira el spinner (40 MB, es el paso largo)
function download_jar {
	local url="$1"

	if ! spin_run curl -fsSL -o server.jar.tmp "$url"; then
		rm -f server.jar.tmp
		log_msg "${RED}Error al descargar el servidor JAR: ${url}${RES}"
		return 1
	fi
	if ! jar_valido server.jar.tmp; then
		rm -f server.jar.tmp
		log_msg "${RED}El archivo descargado no es un JAR valido: ${url}${RES}"
		return 1
	fi
	mv server.jar.tmp server.jar
	log_msg "${YELLOW}${BOLD}Descarga del servidor JAR completada${RES}"
	return 0
}

# --- Paso 1: server JAR ---
step_begin "Server JAR"

if jar_valido server.jar; then
	log_msg "${BLUE}Server JAR existente${RES}"
else
	JAR_DOWNLOAD=$(get_server_jar_url "$PROJECT" "$MINECRAFT_VERSION") || exit 1
	download_jar "$JAR_DOWNLOAD" || exit 1
fi

step_end "Server JAR"

# --- Paso 2: EULA ---
step_begin "EULA"
echo "eula=true" > eula.txt
log_msg "${YELLOW}Archivo Eula creado.${RES}"
step_end "EULA"

# --- Paso 3: icono ---
step_begin "Icono"
fetch_file "https://raw.githubusercontent.com/spectrasonic117/Server-Assets/master/ServerAssets/nineblock_icon.png" server-icon.png \
	&& log_msg "${GREEN}Icono Servidor creado.${RES}"
step_end "Icono"

# --- Paso 4: configuraciones ---
step_begin "Configuraciones"

mkdir -p config

# Server Config
CONFIG_BASE="https://raw.githubusercontent.com/spectrasonic117/mkserver/refs/heads/master/server_config"
install_configs() {
	fetch_file "${CONFIG_BASE}/bukkit.yml" bukkit.yml
	fetch_file "${CONFIG_BASE}/pufferfish.yml" pufferfish.yml
	fetch_file "${CONFIG_BASE}/purpur.yml" purpur.yml
	fetch_file "${CONFIG_BASE}/spigot.yml" spigot.yml
	fetch_file "${CONFIG_BASE}/server_TUI.py" server_TUI.py

	# Paper Config
	fetch_file "${CONFIG_BASE}/config/paper-global.yml" ./config/paper-global.yml
	fetch_file "${CONFIG_BASE}/config/paper-world-defaults.yml" ./config/paper-world-defaults.yml
}
spin_run install_configs
step_end "Configuraciones"

# --- Paso 5: server.properties ---
step_begin "server.properties"
clear_screen

if [[ -f server.properties ]]; then
	log_msg "${BLUE}server.properties existente, se conserva.${RES}"
else
	echo "${BOLD}${YELLOW}Configure ${BLUE}server.properties: ${RES}"

	# Solo se preguntan gamemode y difficulty.
	# El resto ya tiene valor fijo arriba (o se define con un flag).
	# Con -y no se pregunta nada: se usan los valores por defecto.

	# Gamemode: --gamemode, -y o menu
	if [[ -n "$OPT_GAMEMODE" ]]; then
		GAMEMODE="$OPT_GAMEMODE"
	elif [[ -n "$ASSUME_YES" ]]; then
		GAMEMODE="survival"
	else
		SELECT_PROMPT="${GREEN}Select Gamemode:${RES}"
		options=("survival" "creative" "adventure" "spectator")
		select_option "${options[@]}"
		GAMEMODE="${options[$?]}"
		clear_screen
	fi

	# Difficulty: --difficulty, -y o menu (el cursor arranca en normal)
	if [[ -n "$OPT_DIFFICULTY" ]]; then
		DIFFICULTY="$OPT_DIFFICULTY"
	elif [[ -n "$ASSUME_YES" ]]; then
		DIFFICULTY="normal"
	else
		SELECT_PROMPT="${GREEN}Select Difficulty:${RES}"
		SELECT_DEFAULT=2
		options=("peaceful" "easy" "normal" "hard")
		select_option "${options[@]}"
		DIFFICULTY="${options[$?]}"
		clear_screen
	fi

	# Los flags de numeros y online-mode sobrescriben los valores fijos
	if [[ -n "$OPT_MAXPLAYERS" ]]; then MXPLAYERS="$OPT_MAXPLAYERS"; fi
	if [[ -n "$OPT_VIEW" ]]; then VIEWDISTANCE="$OPT_VIEW"; fi
	if [[ -n "$OPT_SIM" ]]; then SIMDISTANCE="$OPT_SIM"; fi
	if [[ -n "$OPT_ONLINEMODE" ]]; then ONLINEMODE="$OPT_ONLINEMODE"; fi

	# Un servidor sin whitelist y sin online-mode queda abierto a cualquiera
	if [[ "$WHITELIST" != "true" && "$ONLINEMODE" == "false" ]]; then
		echo "${YELLOW}Aviso: white-list=false y online-mode=false. Cualquiera puede entrar con tu nombre.${RES}"
	fi

	# MOTD: --motd, o el valor por defecto (Enter lo acepta)
	if [[ -n "$MOTD_ARG" ]]; then
		MOTD="$MOTD_ARG"
	elif [[ -n "$ASSUME_YES" ]]; then
		MOTD="$MOTD_DEFAULT"
	else
		ask_default "MOTD [${MOTD_DEFAULT}]: " MOTD "${MOTD_DEFAULT}"
	fi
	# Las preguntas limpian la pantalla: la barra se redibuja al volver
	clear_screen
	progress_draw

	# El heredoc expande $MOTD una vez y no re-expande su contenido:
	# solo hay que dejarlo en una linea (un salto rompe el archivo)
	MOTD="${MOTD//$'\r'/}"
	MOTD="${MOTD//$'\n'/ }"

	# RCON escucha en otro puerto: el del juego + 10 (25565 -> 25575)
	RCON_PORT=$((SERVER_PORT + 10))
	# Clave aleatoria por servidor: la fija anterior estaba publicada en el repo
	RCON_PASSWORD=$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 24 2>/dev/null)
	if [[ -z "$RCON_PASSWORD" ]]; then
		RCON_PASSWORD="cambia-esta-clave"
	fi

	if [[ -n "$PROGRESS_TTY" ]]; then
		printf "\n${MC_DIM}  ╭─${RES} ${BOLD}${MC_GOLD}Resumen del servidor${RES}\n"
		printf "${MC_DIM}  │${RES}  Modo ${BOLD}${GAMEMODE}${RES}${MC_DIM} · ${RES}Dificultad ${BOLD}${DIFFICULTY}${RES}\n"
		printf "${MC_DIM}  │${RES}  Jugadores ${BOLD}${MXPLAYERS}${RES}${MC_DIM} · ${RES}View ${BOLD}${VIEWDISTANCE}${RES}${MC_DIM} · ${RES}Sim ${BOLD}${SIMDISTANCE}${RES}\n"
		printf "${MC_DIM}  │${RES}  Puerto ${BOLD}${SERVER_PORT}${RES}${MC_DIM} · ${RES}RCON ${BOLD}${RCON_PORT}${RES}\n"
		printf "${MC_DIM}  ╰──────────────────────────────────${RES}\n"
	else
		log_msg "${BLUE}Resumen:${RES} ${GAMEMODE}/${DIFFICULTY}, max ${MXPLAYERS}, view ${VIEWDISTANCE}, sim ${SIMDISTANCE}, puerto ${SERVER_PORT}, rcon ${RCON_PORT}"
	fi

	cat <<EOF > server.properties
enable-jmx-monitoring=false
rcon.port=${RCON_PORT}
level-seed=
gamemode=${GAMEMODE}
enable-command-block=${ENABLECB}
enable-query=false
generator-settings={}
enforce-secure-profile=false
level-name=world
motd=${MOTD}
query.port=${SERVER_PORT}
pvp=${PVP}
generate-structures=true
max-chained-neighbor-updates=1000000
difficulty=${DIFFICULTY}
network-compression-threshold=256
max-tick-time=60000
require-resource-pack=false
use-native-transport=true
max-players=${MXPLAYERS}
online-mode=${ONLINEMODE}
enable-status=true
allow-flight=${ALLOWFLIGHT}
initial-disabled-packs=
broadcast-rcon-to-ops=true
view-distance=${VIEWDISTANCE}
server-ip=
resource-pack-prompt=
allow-nether=${ALLOWNETHER}
server-port=${SERVER_PORT}
enable-rcon=true
sync-chunk-writes=false
server-name=${FOLDER_NAME}
op-permission-level=4
prevent-proxy-connections=false
hide-online-players=false
resource-pack=
entity-broadcast-range-percentage=100
simulation-distance=${SIMDISTANCE}
rcon.password=${RCON_PASSWORD}
player-idle-timeout=0
debug=false
force-gamemode=false
rate-limit=0
hardcore=${HARDCORE}
white-list=${WHITELIST}
broadcast-console-to-ops=true
spawn-npcs=${SPAWNNPCS}
spawn-animals=${SPAWNANIMALS}
log-ips=false
function-permission-level=2
initial-enabled-packs=vanilla
level-type=minecraft:normal
text-filtering-config=
spawn-monsters=${SPAWNMONSTERS}
enforce-whitelist=false
spawn-protection=0
resource-pack-sha1=
max-world-size=29999984
EOF
	log_msg "${GREEN}server.properties creado.${RES}"
fi
step_end "server.properties"


# --- Plugins ---
# Devuelve "url|nombre|version|archivo" de la ultima version compatible en Modrinth
get_modrinth_latest() {
    local project="$1"
    if [[ -z "$MINECRAFT_VERSION" ]]; then
        echo "Error: MINECRAFT_VERSION not set" >&2
        return 1
    fi

    # Priority of loaders: purpur, paper, bukkit
    local loader_priority=("purpur" "paper" "bukkit")

    # Convert loader_priority to a JSON array
    local loader_priority_json
    loader_priority_json=$(printf '%s\n' "${loader_priority[@]}" | jq -R . | jq -s .)
    if [[ -z "$loader_priority_json" || "$loader_priority_json" == "[]" ]]; then
        loader_priority_json='["purpur","paper","bukkit"]'
    fi

    # Sin sort, Modrinth devuelve la version mas reciente primero: no reordenar
    curl -s "https://api.modrinth.com/v2/project/$project/version" |
    jq -r --arg mc "$MINECRAFT_VERSION" --argjson loader_priority "$loader_priority_json" '
        .[] |
        select(.game_versions | index($mc)) |
        select(.loaders | any(. as $loader | $loader_priority | index($loader))) |
        "\(.files[0].url)|\(.name)|\(.version_number)|\(.files[0].filename)"
    ' | head -n 1
}

# plugins/<Nombre>_v<version>.jar, limpiando una "v" inicial del numero
# y los caracteres que algunos proyectos meten en version_number (TAB: "6.2.1,1.20.5-1.21.4")
plugin_path() {
    local filename="$1"
    local version_number="$2"
    local seguro="${version_number#v}"

    seguro="${seguro//[^A-Za-z0-9._-]/_}"
    echo "plugins/${filename}_v${seguro}.jar"
}

# Descarga un plugin de Modrinth
download_modrinth_plugin() {
    local project="$1"
    local filename="$2"
    local result
    result=$(get_modrinth_latest "$project")
    if [[ -z "$result" ]]; then
        echo "${RED}  ${filename}: sin version para ${MINECRAFT_VERSION} en Modrinth (${project})${RES}"
        return 1
    fi
    IFS='|' read -r url version_name version_number file_info <<< "$result"

    local destino
    destino=$(plugin_path "$filename" "$version_number")
    echo "  ${filename} ${version_number} (${version_name})"
    if curl -fsSL -o "${destino}.tmp" "$url"; then
        rm -f "plugins/${filename}_v"*.jar
        mv "${destino}.tmp" "${destino}"
        return 0
    fi
    rm -f "${destino}.tmp"
    echo "${RED}  ${filename}: fallo al descargar ${url}${RES}"
    return 1
}

# Plugins que solo se publican en GitHub Releases: repo|Nombre|patron-del-asset
GITHUB_PLUGINS=(
    "SkriptLang/skript-reflect|SkriptReflect|skript-reflect-.*\.jar"
)

download_github_plugin() {
    local repo="$1"
    local filename="$2"
    local patron="$3"
    local release
    release=$(curl -s "https://api.github.com/repos/${repo}/releases/latest")
    local url
    url=$(echo "$release" | jq -r --arg patron "$patron" \
        '[.assets[]? | select(.name | test($patron))] | .[0].browser_download_url // empty' 2>/dev/null)
    if [[ -z "$url" ]]; then
        echo "${RED}  ${filename}: no se encontro release en ${repo}${RES}"
        return 1
    fi
    local destino="plugins/${filename}.jar"
    echo "  ${filename} ($(echo "$release" | jq -r '.tag_name // "?"'))"
    if curl -fsSL -o "${destino}.tmp" "$url"; then
        mv "${destino}.tmp" "${destino}"
        return 0
    fi
    rm -f "${destino}.tmp"
    echo "${RED}  ${filename}: fallo al descargar ${url}${RES}"
    return 1
}

declare -a MODRINTH_PLUGINS=(
    "antipopup:AntiPopup"
    "luckperms:LuckPerms"
    "skript:Skript"
    "commandapi:CommandAPI"
    "plugmanx:PlugMan"
    "voidgen:VoidGen"
    "tab-was-taken:TAB"
    "fastasyncworldedit:FAWE"
)

mkdir -p plugins

# --- Paso 6: plugins ---
# La salida de cada plugin se muestra al final del paso, no encima del spinner
install_plugins() {
	local errors=0
	local plugin repo name patron

	echo "${GREEN}Descargando plugins para ${MINECRAFT_VERSION}:${RES}"
	for plugin in "${MODRINTH_PLUGINS[@]}"; do
		download_modrinth_plugin "${plugin%%:*}" "${plugin#*:}" || errors=$((errors + 1))
	done
	for plugin in "${GITHUB_PLUGINS[@]}"; do
		IFS='|' read -r repo name patron <<< "$plugin"
		download_github_plugin "$repo" "$name" "$patron" || errors=$((errors + 1))
	done

	if [[ $errors -gt 0 ]]; then
		echo "${YELLOW}${errors} plugin(s) no se pudieron descargar; el servidor arranca igual.${RES}"
	fi
	return 0
}

step_begin "Plugins"
spin_run install_plugins
step_end "Plugins"


# --- Paso 7: start.sh ---
step_begin "start.sh"
cat <<EOF > start.sh
#!/usr/bin/env sh
exec java -Xms${INIT_RAM} -Xmx${MAX_RAM} --add-modules=jdk.incubator.vector -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 -XX:G1RSetUpdatingPauseTimePercent=5 -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem -XX:MaxTenuringThreshold=1 -Dusing.aikars.flags=https://mcflags.emc.gs -Daikars.new.flags=true -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1HeapRegionSize=8M -XX:G1ReservePercent=20 -jar server.jar nogui "\$@"
EOF
chmod +x start.sh
chmod +x server.jar
step_end "start.sh"

# 100%: el servidor esta listo
progress_done "${PROJECT} ${MINECRAFT_VERSION} creado en $(pwd)"

# -y o sin terminal: no se arranca nada, el servidor queda listo
if [[ -n "$ASSUME_YES" || ! -t 0 ]]; then
	echo "Para arrancarlo: cd ${FOLDER_NAME} && ./start.sh  (o python3 server_TUI.py)"
	exit 0
fi

# La TUI necesita python3 con textual y psutil
PYTHON_BIN=""
for candidato in python3 python; do
	if command -v "$candidato" >/dev/null 2>&1; then
		PYTHON_BIN="$candidato"
		break
	fi
done

if [[ -z "$PYTHON_BIN" || ! -f server_TUI.py ]]; then
	echo "${YELLOW}Sin python o sin server_TUI.py: arranca con ./start.sh${RES}"
	exit 0
fi

if ! "$PYTHON_BIN" -c "import textual, psutil" >/dev/null 2>&1; then
	if [[ -n "$PROGRESS_TTY" ]]; then
		printf "\n${MC_DIM}  ╭─${RES} ${YELLOW}${ICON_CROSS} La TUI necesita textual y psutil${RES}\n"
		printf "${MC_DIM}  │  Instala: ${RES}${BOLD}pip install textual psutil${RES}\n"
		printf "${MC_DIM}  │  O arranca con: ${RES}${BOLD}${MC_GOLD}./start.sh${RES}\n"
		printf "${MC_DIM}  ╰──────────────────────────────────${RES}\n"
	else
		echo "${YELLOW}La TUI necesita textual y psutil: pip install textual psutil${RES}"
		echo "Arranca el servidor con ./start.sh"
	fi
	exit 0
fi

while true; do
	if [[ -n "$PROGRESS_TTY" ]]; then
		printf "\n${MC_EMERALD}  ▸ ${RES}${BOLD}Run ${PROJECT} ${MINECRAFT_VERSION} Server?${RES} ${MC_DIM}(${RES}${MC_EMERALD}Y${RES}${MC_DIM}/${RES}${RED}N${RES}${MC_DIM})${RES} "
	else
		printf "${BLUE}Run ${PROJECT} ${MINECRAFT_VERSION} Server?: ${YELLOW}(Y/N)${RES} "
	fi
	read -r yn || exit 0
	case $yn in
		[Yy]* )
			"$PYTHON_BIN" server_TUI.py
			exit 0
			;;
		[Nn]* )
			if [[ -n "$PROGRESS_TTY" ]]; then
				printf "\n  ${MC_DIM}Saliendo... Usa ${BOLD}${MC_GOLD}./start.sh${RES}${MC_DIM} o ${BOLD}python3 server_TUI.py${RES}${MC_DIM} para iniciar luego.${RES}\n"
			fi
			exit 0
			;;
		* )
			echo "  ${YELLOW}Responde Y o N por favor.${RES}"
			;;
	esac
done
