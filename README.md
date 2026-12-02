# DevDash

**Entorno de desarrollo integrado para terminales, basado en tmux, fzf y Bash.**

DevDash reúne en una única ventana las herramientas de consulta y operación que suelen distribuirse entre varias
terminales: navegación por los ficheros del proyecto, visualización del contenido seleccionado, una shell interactiva y
un monitor del entorno de ejecución. El monitor integra información de Docker, Git, puertos TCP, Kubernetes y comandos
definidos por el usuario; también permite sustituirlo por `btop` para consultar el estado del sistema.

El objetivo del proyecto es proporcionar un entorno de trabajo persistente, configurable y de bajo consumo, sin imponer
cambios en la configuración habitual de tmux ni en la instalación personal de `btop`.

![DevDash con datos de ejemplo: árbol de ficheros, visor de código y monitor de contenedores](docs/dashboard.png)

*Vista de ejemplo con el tema `hacker`. El proyecto, los ficheros, los contenedores y los logs son ficticios.*

## Características principales

- **Navegación contextual:** el árbol de ficheros sigue el directorio de trabajo de la shell y muestra el estado de Git.
- **Visor integrado:** presenta el fichero seleccionado, con resaltado de sintaxis y desplazamiento. Admite distintos
  tipos de contenido cuando están instaladas las herramientas opcionales correspondientes.
- **Monitor operativo:** agrupa en pestañas la información de Docker, Git, puertos, Kubernetes y comandos
  personalizados.
- **Vistas intercambiables:** cada lado de la interfaz puede mostrar sus paneles de trabajo; el monitor también puede
  sustituirse por `btop`.
- **Sesión persistente:** al cerrar la ventana, la sesión puede permanecer activa en segundo plano. Al volver a abrir
  DevDash se recuperan el layout, el foco, las vistas, las pestañas, el estado del árbol y el directorio de trabajo.
- **Estado recuperable:** la configuración y el estado de la sesión se almacenan por separado. La restauración tras
  reiniciar el equipo permite recuperar el contexto de trabajo persistido.
- **Configuración extensible:** los ajustes se administran mediante un menú interactivo o mediante un fichero INI. Se
  pueden personalizar la paleta, el layout, las teclas, las pestañas y los comandos.
- **Integración no intrusiva:** DevDash utiliza un servidor tmux independiente y no necesita modificar `~/.tmux.conf`.

---

## Índice

1. [Requisitos](#1-requisitos)
2. [Instalación](#2-instalación)
3. [Uso](#3-uso)
4. [Personalización](#4-personalización)
5. [Ficheros y rutas](#5-ficheros-y-rutas)
6. [Arquitectura](#6-arquitectura)
7. [Desarrollo y mantenimiento](#7-desarrollo-y-mantenimiento)
8. [Pruebas aisladas](#8-pruebas-aisladas)
9. [Solución de problemas](#9-solución-de-problemas)

---

## 1. Requisitos

DevDash se ha probado en **Debian 13 con GNOME**. La tabla indica las versiones mínimas y las utilizadas durante las
pruebas.

### 1.1. Dependencias obligatorias

| Herramienta | Versión mínima | Versión probada | Paquete Debian/Ubuntu |
|-------------|----------------|-----------------|-----------------------|
| Bash        | 5.0            | 5.2             | `bash`                |
| tmux        | 3.3            | 3.6a            | `tmux`                |
| fzf         | **0.59**       | 0.60            | Release de GitHub     |
| zsh         | -              | 5.9             | `zsh`                 |
| Git         | -              | -               | `git`                 |
| Python 3    | -              | -               | `python3`             |
| curl        | -              | -               | `curl`                |
| jq          | -              | -               | `jq`                  |
| less        | -              | -               | `less`                |
| awk         | -              | -               | `gawk`                |

> **Nota:** la versión de `fzf` incluida en los repositorios de algunas distribuciones puede ser anterior a la
> requerida. En ese caso, instala una release compatible desde el repositorio oficial del proyecto. Si la versión de
> tmux de la distribución no alcanza el mínimo indicado, será necesario instalar una versión más reciente.

### 1.2. Dependencias opcionales

Las siguientes herramientas habilitan funcionalidades adicionales. Su ausencia no impide utilizar el núcleo de DevDash.

| Herramienta   | Funcionalidad habilitada                                       | Paquete Debian/Ubuntu  |
|---------------|----------------------------------------------------------------|------------------------|
| Tilix y dconf | Ventana de DevDash, perfil de terminal y colores               | `tilix dconf-cli`      |
| gsettings     | Configuración del atajo `Ctrl+Alt+T` en GNOME                  | `libglib2.0-bin`       |
| btop          | Vista de monitorización del sistema                            | `btop`                 |
| Docker        | Pestaña Docker, logs y shells de contenedores                  | Instalación de Docker  |
| kubectl       | Pestaña Kubernetes                                             | Instalación de kubectl |
| batcat        | Resaltado de sintaxis en el visor y en los diffs               | `bat`                  |
| tree          | Representación de directorios en el visor                      | `tree`                 |
| chafa         | Visualización de imágenes en el visor                          | `chafa`                |
| pdftotext     | Extracción de texto de documentos PDF                          | `poppler-utils`        |
| unzip         | Inspección de archivos ZIP                                     | `unzip`                |
| xclip         | Copia de rutas, URL y comandos mediante `y`                    | `xclip`                |
| notify-send   | Notificaciones de contenedores con problemas                   | `libnotify-bin`        |
| code          | Apertura de ficheros en Visual Studio Code mediante `o`        | Instalación de VS Code |
| ss            | Propietario de los puertos TCP en escucha                      | `iproute2`             |
| xdg-open      | Apertura de recursos mediante la aplicación predeterminada     | `xdg-utils`            |

Para comprobar las dependencias disponibles sin modificar el sistema:

```bash
./install.sh --check
```

---

## 2. Instalación

Desde el directorio del proyecto, ejecuta:

```bash
cd devdash
./install.sh
```

### 2.1. Operaciones realizadas por el instalador

1. **Verificación del entorno.** Comprueba las dependencias obligatorias y detiene la instalación si falta alguna.
2. **Copia de seguridad.** Si detecta una instalación anterior, guarda una copia en
   `~/.local/share/devdash/backup-<fecha>/`.
3. **Instalación de ejecutables y librerías.** Copia los scripts a `~/.local/bin/` y la librería compartida, los
   valores predeterminados y los temas a `~/.local/lib/devdash/`. Cada fichero se sustituye de forma atómica para evitar
   que una actualización deje archivos parcialmente escritos.
4. **Inicialización de la configuración.** Crea `~/.config/devdash/devdash.conf` si todavía no existe. El fichero
   contiene una copia comentada de los valores predeterminados. También prepara la configuración específica de `btop`.
5. **Integración con Tilix.** Crea el perfil `DevDash`, configurado sin barra de desplazamiento ni campana y con cursor
   de bloque. Su UUID se guarda en `~/.config/devdash/tilix-profile-uuid`. La paleta de colores se aplica
   posteriormente a partir del tema seleccionado.
6. **Atajo de GNOME.** Añade `Ctrl+Alt+T` para ejecutar `devdash`. Si el atajo ya está asignado a otra aplicación,
   GNOME puede advertir del conflicto en la configuración del teclado.
7. **Integración con zsh.** Añade a `~/.zshrc` un bloque delimitado por `# >>> devdash >>>` que carga `devdash.zsh`.
   Este hook mantiene sincronizado el directorio de la shell con el árbol de ficheros. Si `~/.zshrc` ya carga
   `devdash.zsh`, no añade nada.

El instalador **no sobrescribe** los siguientes ficheros o recursos existentes:

- `~/.config/devdash/devdash.conf`
- `~/.config/devdash/xdg/btop/btop.conf`
- Un perfil de Tilix que ya haya sido creado previamente.

### 2.2. Opciones del instalador

| Opción                | Descripción                                                                                                                                    |
|-----------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| `--prefix DIR`        | Instala los ejecutables en `DIR/bin` y las librerías en `DIR/lib/devdash`. Por defecto utiliza `~/.local`. `DIR/bin` debe estar en `PATH`.      |
| `--no-tilix`          | Omite la creación del perfil de Tilix.                                                                                                         |
| `--no-shortcut`       | No modifica los atajos de GNOME.                                                                                                               |
| `--no-zshrc`          | No modifica `~/.zshrc`. En ese caso, carga manualmente el hook con `source ~/.config/devdash/devdash.zsh`.                                     |
| `--check`             | Comprueba las dependencias sin instalar.                                                                                                       |
| `--uninstall`         | Elimina los scripts, la librería, el atajo y el bloque de integración de `~/.zshrc`. Conserva la configuración y el estado.                     |
| `--uninstall --purge` | Además de desinstalar, elimina `~/.config/devdash`, el estado persistido y el perfil de Tilix.                                                 |

### 2.3. Actualización

Para actualizar DevDash, ejecuta de nuevo `./install.sh` desde la versión actualizada del repositorio.

Si el dashboard está abierto, cierra la ventana y vuelve a abrirlo para iniciar la versión nueva. Ten en cuenta que,
cuando `session.on_close = keep`, cerrar la ventana únicamente oculta la sesión: el servidor tmux continúa activo.

Para terminar completamente la sesión antes de actualizar o reiniciar:

```bash
tmux -L devdash kill-server
```

### 2.4. Uso sin Tilix

El ejecutable `devdash` es el lanzador específico de Tilix. El dashboard propiamente dicho se inicia mediante
`devdash-tmux [DIR]`, por lo que puede utilizarse desde cualquier terminal compatible con truecolor. Por ejemplo, con
Kitty:

```bash
kitty -e devdash-tmux
```

En escritorios o terminales distintos de Tilix, configura lo siguiente para que DevDash no intente modificar la paleta
del perfil de Tilix:

```ini
[theme]
terminal = no
```

---

## 3. Uso

### 3.1. Inicio y cierre

| Operación                          | Comando o acción                                                       |
|------------------------------------|------------------------------------------------------------------------|
| Abrir DevDash                      | `Ctrl+Alt+T` o `devdash [DIR]`                                         |
| Abrir en el último directorio      | `devdash`                                                              |
| Abrir en un directorio concreto    | `devdash /ruta/al/proyecto`                                            |
| Abrir sin Tilix                    | `devdash-tmux [DIR]`                                                   |
| Consultar la ayuda                 | `Alt+?`                                                                |
| Abrir el personalizador            | `Alt+,` o `devdash-customize`                                          |
| Cerrar la ventana                  | Cerrar Tilix; la sesión se conserva si `session.on_close = keep`       |
| Finalizar la sesión                | `tmux -L devdash kill-server`                                          |

Sin argumento, DevDash utiliza el último directorio de trabajo guardado. Si la restauración está deshabilitada, utiliza
`session.start_dir`.

Como comodidad, se puede definir un alias en `~/.zshrc`:

```bash
alias dev=devdash
```

### 3.2. Organización de la interfaz

La interfaz se distribuye en dos lados principales:

- **Lado de ficheros:** permite alternar entre el árbol de ficheros y la shell. El visor ocupa un panel propio junto al
  árbol, según el layout configurado.
- **Lado del monitor:** permite alternar entre el monitor operativo y `btop`.

Los paneles que no están visibles permanecen activos en una ventana interna de reserva. Por tanto, cambiar de vista no
implica iniciar de nuevo los procesos ni perder su estado.

### 3.3. Atajos principales

Atajos de la configuración predeterminada:

| Tecla             | Acción                                                                 |
|-------------------|------------------------------------------------------------------------|
| `Alt+h` / `Alt+l` | Cambiar al panel de la izquierda o de la derecha                       |
| `Alt+j` / `Alt+k` | Alternar la vista del lado: ficheros/shell o monitor/btop              |
| `F1`              | Mostrar ficheros                                                       |
| `F2`              | Mostrar shell                                                          |
| `F3`              | Mostrar monitor                                                        |
| `F4`              | Mostrar btop                                                           |
| `Alt+w`           | Cambiar a la siguiente ventana (dashboard, shells de contenedores o comandos) |
| `Alt+z`           | Ampliar o restaurar el panel enfocado                                  |
| `Alt+?`           | Mostrar la ayuda                                                       |
| `Alt+,`           | Abrir el personalizador                                                |

También existe una tecla de prefijo configurable. Por defecto, `Ctrl+Space` seguido de una letra ejecuta acciones como:

| Secuencia                              | Acción                                              |
|----------------------------------------|-----------------------------------------------------|
| `Ctrl+Space`, `t`                      | Árbol de ficheros                                   |
| `Ctrl+Space`, `v`                      | Visor                                               |
| `Ctrl+Space`, `s`                      | Shell                                               |
| `Ctrl+Space`, `m`                      | Monitor                                             |
| `Ctrl+Space`, `b`                      | btop                                                |
| `Ctrl+Space`, `d` / `g` / `p` / `k` / `c` | Pestañas Docker, Git, ports, Kubernetes y commands |

Las teclas disponibles se muestran en la línea de ayuda situada debajo de la barra superior.

### 3.4. Interacción con las listas

Las listas del árbol, el monitor y el personalizador se basan en `fzf` y disponen de dos modos de interacción:

- **Modo normal:** las teclas individuales ejecutan las acciones asociadas (`j` y `k` mueven el cursor).
- **Modo de búsqueda:** al pulsar `/`, las teclas pasan a introducir texto para filtrar los elementos. `Esc` borra el
  filtro y, pulsado de nuevo, cierra la búsqueda y devuelve el control al modo normal.

### 3.5. Monitor operativo

El monitor agrupa la información en pestañas. Las pestañas disponibles pueden configurarse y ordenarse desde
`monitor.tabs`.

| Pestaña    | Información mostrada                          | Acciones principales                                                                                                                                                    |
|------------|-----------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `docker`   | Contenedores agrupados por proyecto Compose   | `Enter`: shell y logs; `l`: logs; `s`: estadísticas; `i`: inspect; `R`: restart; `x`: stop/start. En un proyecto: `Enter` pliega o despliega, `l` muestra los logs combinados y `f` cambia el nivel de detalle. |
| `git`      | Cambios y commits del repositorio             | `[` y `]`: cambiar de subpestaña; `Enter`: editar el fichero o consultar el commit; `a`: stage; `u`: unstage; `o`: abrir en VS Code; `y`: copiar.                        |
| `ports`    | Puertos TCP en escucha y proceso propietario  | `Enter`: abrir; `y`: copiar la URL; `l`: consultar logs; `e`: abrir una shell; `x`: finalizar el proceso.                                                                |
| `k8s`      | Pods, deployments y services                  | `c`: kubeconfig y contexto; `n`: namespace; `Enter`: shell y logs; `l`: logs; `i`: describe; `R`: restart.                                                              |
| `commands` | Comandos personalizados y su estado           | `Enter`: ejecutar; `e`: editar en el personalizador; `y`: copiar.                                                                                                       |

El monitor aplica dos estrategias para reducir el coste de ejecución:

1. Solo actualiza los datos mientras el panel está visible.
2. Antes de recargar una vista, comprueba si los datos han cambiado.

Por tanto, cuando el dashboard permanece en reposo o el monitor está oculto, la actividad de refresco se reduce
considerablemente. La tecla `r` fuerza una actualización manual.

---

## 4. Personalización

DevDash ofrece dos mecanismos complementarios de configuración: un menú interactivo y un fichero INI. Ambos modifican
la misma configuración persistente.

### 4.1. Menú interactivo

Abre el personalizador con `Alt+,` o ejecuta:

```bash
devdash-customize
```

| Tecla     | Función                                                               |
|-----------|-----------------------------------------------------------------------|
| `j` / `k` | Desplazarse por los ajustes                                           |
| `Enter`   | Modificar el ajuste: seleccionar una opción o editar el valor actual  |
| `d`       | Restaurar el valor predeterminado; en un comando, eliminarlo          |
| `s`       | Asignar una tecla a un comando                                        |
| `r`       | Ejecutar el comando seleccionado                                      |
| `a`       | Aplicar los cambios sin salir                                         |
| `/`       | Buscar ajustes                                                        |
| `Esc`     | Salir y aplicar los cambios                                           |

Los cambios se escriben en `devdash.conf` en el momento de realizarlos. Los valores modificados se marcan con un punto
de color ámbar a la izquierda. La vista previa muestra la descripción del ajuste, su valor predeterminado y, en el caso
de los colores, una representación de la paleta resultante.

### 4.2. Configuración mediante fichero

El fichero principal es `~/.config/devdash/devdash.conf`. Su formato es INI y admite comentarios. Los ajustes que no
estén definidos explícitamente toman el valor de `~/.local/lib/devdash/defaults.conf`.

Después de modificar el fichero, valida y aplica los cambios:

```bash
devdash-config --check
devdash-config --apply
```

`--check` comprueba, entre otros aspectos, las teclas duplicadas, los colores mal formados y los valores no
reconocidos. `--apply` actualiza en la sesión activa las teclas, los colores, los paneles y el layout.

También es posible consultar y modificar opciones individuales desde la shell:

```bash
devdash-config --get layout.sides
devdash-config --set monitor.tabs "docker git commands"
devdash-config --unset monitor.tabs
```

`--unset` elimina la definición explícita y hace que vuelva a aplicarse el valor predeterminado.

### 4.3. Secciones de configuración

| Sección          | Parámetros principales                                                                                              |
|------------------|---------------------------------------------------------------------------------------------------------------------|
| `[theme]`        | `preset` (`hacker`, `ocean`, `amber`, `mono`, `violet`), `terminal` (`yes`/`no`) y colores individuales.            |
| `[layout]`       | Orden de los lados (`sides`), distribución de ficheros (`files`), vistas iniciales (`left`, `right`), visibilidad de paneles y anchos. |
| `[session]`      | Comportamiento al cerrar (`on_close = keep/end`), restauración (`restore`) y directorio inicial (`start_dir`).      |
| `[monitor]`      | Pestañas y orden (`tabs`), intervalo de refresco (`refresh`) y altura del detalle (`details`).                      |
| `[bar]`          | Elementos de las zonas izquierda y derecha de la barra, e intervalo de actualización.                               |
| `[keys]`         | Atajos globales sin prefijo.                                                                                        |
| `[prefix-keys]`  | Tecla de prefijo y acciones asociadas.                                                                              |
| `[commands]`     | Definición de comandos personalizados.                                                                              |
| `[command-keys]` | Teclas asignadas a los comandos personalizados.                                                                     |

#### Tema y colores

La sección `[theme]` admite los temas incluidos: `hacker`, `ocean`, `amber`, `mono` y `violet`. También permite definir
colores individualmente mediante valores hexadecimales `#rrggbb`:

```ini
[theme]
preset = ocean
terminal = yes
bg = #101820
surface = #17232e
selection = #263b4d
line = #30485a
faint = #405466
fg = #d5e0e8
bright = #ffffff
muted = #9aabba
dim = #718293
accent = #57c7ff
accent2 = #8be9fd
accent_dim = #287da3
info = #6cb6ff
warn = #e5b567
error = #ef6a6a
blue = #75a7ff
magenta = #c792ea
```

Los colores no definidos se heredan del tema `hacker`. Las variantes claras de la paleta de terminal, como `error2` o
`info2`, se calculan automáticamente cuando no se especifican.

#### Layout

`layout.sides` determina el orden de los lados (`files monitor` o `monitor files`) y `layout.files` la disposición del
área de ficheros (`tree viewer` o `viewer tree`).

Los parámetros `left` y `right` establecen qué vista aparece inicialmente en cada lado. Los ajustes `viewer`, `system`
y `notifications` habilitan o deshabilitan funcionalidades. Los parámetros `tree_width`, `monitor_width` y
`system_width` aceptan una anchura con porcentaje, mínimo y máximo, expresados en columnas (por ejemplo,
`36% 72 100`).

#### Teclas

Las teclas se expresan con la nomenclatura de tmux:

| Prefijo          | Tecla             |
|------------------|-------------------|
| `M-`             | Alt               |
| `C-`             | Ctrl              |
| `S-`             | Shift             |
| `F1`, `F2`, etc. | Teclas de función |

Para asignar varias teclas a una misma acción, sepáralas mediante espacios:

```ini
[keys]
switch_side = M-j M-k
```

### 4.4. Comandos personalizados

Los comandos definidos por el usuario se ejecutan en el directorio de trabajo actual de la shell del dashboard y se
muestran en una ventana independiente, con salida en directo. Ejemplo:

```ini
[commands]
tests = make test
up = docker compose up -d
migrate = docker compose run --rm django python manage.py migrate

[command-keys]
tests = T
```

Al finalizar la ejecución, la ventana muestra el código de salida. La tecla `r` vuelve a ejecutar el comando; cualquier
otra tecla cierra la ventana.

El estado de ejecución y las últimas líneas de salida se conservan y se muestran en la pestaña `commands` del monitor.

### 4.5. Temas personalizados

Para añadir un tema propio:

1. Crea `~/.config/devdash/themes/<nombre>.conf`.
2. Incluye una sección `[theme]` con los colores que quieras definir.
3. Selecciona el tema mediante `preset = <nombre>`.

Puedes utilizar como plantilla `lib/devdash/themes/ocean.conf`. El nombre debe ser distinto de los temas incluidos, ya
que estos tienen prioridad durante la resolución. Los colores no definidos se completan con los valores del tema
`hacker`.

Un tema controla de forma coordinada:

- La apariencia de tmux.
- Los colores de las listas de `fzf`.
- La barra superior.
- El árbol de ficheros (`tree.py` recibe la paleta en `DEVDASH_TREE_PALETTE`) y los directorios de la vista previa.
- El tema generado para `btop`.
- La paleta del perfil de Tilix, cuando `terminal = yes`.

---

## 5. Ficheros y rutas

DevDash separa los ejecutables, las librerías, la configuración del usuario y el estado de ejecución. Esta separación
permite actualizar el programa sin sobrescribir las preferencias ni el contexto de trabajo.

| Ruta                                   | Contenido                                                                                                              | Modificable por el usuario                     |
|----------------------------------------|------------------------------------------------------------------------------------------------------------------------|------------------------------------------------|
| `~/.local/bin/devdash*`                | Scripts ejecutables                                                                                                    | No; se actualizan mediante el instalador       |
| `~/.local/lib/devdash/`                | Librería compartida, `defaults.conf`, temas y `tree.py`                                                                | No; se actualiza mediante el instalador        |
| `~/.config/devdash/devdash.conf`       | Configuración principal                                                                                                | Sí                                             |
| `~/.config/devdash/themes/`            | Temas personalizados                                                                                                   | Sí                                             |
| `~/.config/devdash/devdash.zsh`        | Hook de zsh que sincroniza la shell y el árbol                                                                         | No; lo gestiona la instalación                 |
| `~/.config/devdash/xdg/btop/`          | Configuración y tema de la instancia de btop de DevDash                                                                | `btop.conf` sí; el tema se genera              |
| `~/.config/devdash/tilix-profile-uuid` | UUID del perfil de Tilix                                                                                               | No                                             |
| `~/.local/state/devdash/`              | Estado persistente: directorio, fichero seleccionado, carpetas abiertas, layout, foco, pestañas, contexto de Kubernetes e historial de comandos | Se puede eliminar para reiniciar el estado |
| `$XDG_RUNTIME_DIR/devdash/`            | Estado temporal: cachés, puertos de `fzf`, `tmux.conf` y `config.sh` generados                                         | No; se regenera automáticamente                |

Para comenzar con un estado de sesión limpio, puede eliminarse `~/.local/state/devdash/`. Esta operación no elimina la
configuración de usuario.

---

## 6. Arquitectura

### 6.1. Visión general

DevDash está construido sobre un servidor tmux independiente, con `fzf` como motor de interacción para las listas y
scripts Bash especializados para cada componente.

```text
devdash
  |
  v
Tilix (perfil DevDash)
  |
  v
devdash-tmux  <------------  devdash-config --tmux  (genera tmux.conf desde devdash.conf)
  |
  v
Servidor tmux independiente (tmux -L devdash)
  |
  +-- Sesión devdash
        |
        +-- Ventana main   -->  paneles visibles
        +-- Ventana stash  -->  paneles ocultos, que siguen activos
```

El servidor se identifica mediante `tmux -L devdash` y mantiene una sesión denominada `devdash`. Al utilizar un
servidor propio, DevDash no depende de la configuración global de tmux ni modifica `~/.tmux.conf`.

### 6.2. Gestión de ventanas y paneles

La sesión utiliza dos ventanas principales:

- **`main`:** contiene los paneles que se muestran en la interfaz.
- **`stash`:** conserva los paneles que no están visibles.

Cuando el usuario cambia de vista, los paneles se trasladan entre ambas ventanas mediante `join-pane`. De esta forma,
el proceso asociado a cada panel permanece activo y conserva su estado.

Cada panel mantiene metadatos propios de tmux:

| Opción               | Finalidad                                                  |
|----------------------|------------------------------------------------------------|
| `@name`              | Identificador del panel                                    |
| `@slot`              | Lado lógico al que pertenece (`left` o `right`)            |
| `@label`             | Etiqueta visible del panel                                 |
| `@before` / `@after` | Pestañas vecinas que se muestran en el borde del panel     |
| `@hint`              | Ayuda contextual con las teclas disponibles                |

### 6.3. Listas e interacción

Las listas del árbol, el monitor y el personalizador se implementan mediante `fzf`.

El árbol y el monitor exponen un puerto HTTP local protegido por una clave y utilizan `--listen-unsafe` para recibir
órdenes de actualización. Este mecanismo permite que la shell y los procesos de refresco soliciten una operación
`reload` sin tener que finalizar y volver a iniciar el proceso de `fzf`.

### 6.4. Scripts ejecutables

| Script              | Responsabilidad                                                                                                       |
|---------------------|-----------------------------------------------------------------------------------------------------------------------|
| `devdash`           | Lanzador gráfico: selecciona el directorio de trabajo y abre Tilix con la sesión.                                     |
| `devdash-tmux`      | Crea la sesión o se conecta a la existente; inicializa paneles y restaura el layout.                                  |
| `devdash-switch`    | Gestiona la visibilidad de paneles, los cambios de lado, las pestañas, los popups y la persistencia del layout.       |
| `devdash-config`    | Lee, edita y valida la configuración; genera `tmux.conf`, el tema de btop y los colores de Tilix, y aplica cambios en caliente. |
| `devdash-customize` | Implementa el menú interactivo de configuración.                                                                      |
| `devdash-files`     | Gestiona el árbol de ficheros.                                                                                        |
| `devdash-viewer`    | Presenta el contenido del fichero seleccionado.                                                                       |
| `devdash-preview`   | Genera las vistas previas de los elementos del árbol.                                                                 |
| `devdash-monitor`   | Coordina las pestañas del monitor, la cabecera, el refresco y el despacho de acciones.                                |
| `devdash-docker`    | Obtiene información y ejecuta acciones sobre contenedores Docker.                                                     |
| `devdash-git`       | Presenta el estado del repositorio y gestiona las acciones de Git.                                                    |
| `devdash-ports`     | Consulta los puertos TCP y permite operar sobre sus procesos.                                                         |
| `devdash-k8s`       | Consulta recursos de Kubernetes y permite ejecutar acciones sobre ellos.                                              |
| `devdash-logs`      | Proporciona operaciones compartidas para la consulta de logs.                                                         |
| `devdash-commands`  | Gestiona los comandos personalizados y su historial.                                                                  |
| `devdash-bar`       | Genera la barra superior mediante la status line de tmux.                                                             |
| `devdash-help`      | Genera la ayuda contextual a partir de las teclas configuradas.                                                       |
| `devdash-shellwin`  | Abre ventanas con shells y logs de contenedores o pods.                                                               |
| `devdash-notify`    | Emite notificaciones de escritorio cuando detecta contenedores con problemas y avisa de los cambios de contenedores.  |

### 6.5. Librería compartida

La librería se encuentra en `lib/devdash/`:

| Fichero         | Responsabilidad                                                                                          |
|-----------------|----------------------------------------------------------------------------------------------------------|
| `common.sh`     | Centraliza rutas, estado, paleta de colores y funciones auxiliares. Es cargado por todos los scripts.    |
| `config.sh`     | Lee y combina los ficheros INI, resuelve temas y colores y permite editar `devdash.conf` conservando sus comentarios. |
| `panes.sh`      | Define los paneles, sus comandos, las pestañas asociadas, las teclas y su creación.                      |
| `defaults.conf` | Contiene los valores predeterminados y la plantilla comentada de la configuración del usuario.           |
| `themes/*.conf` | Define los temas incluidos.                                                                              |
| `tree.py`       | Genera la representación del árbol de ficheros con los colores del tema.                                 |

### 6.6. Resolución y generación de la configuración

La configuración efectiva se obtiene combinando tres fuentes:

```text
defaults.conf ------+
                    |
themes/<preset> ----+-->  config.sh (mezcla y resolución)
                    |              |
devdash.conf -------+              v
                       $XDG_RUNTIME_DIR/devdash/config.sh
                                   |
                                   +-- DEVDASH_CONF
                                   +-- DEVDASH_COLOR
                                   +-- c_* (colores de terminal)
```

Las fuentes se aplican por orden de precedencia: los valores predeterminados constituyen la base, el tema seleccionado
aporta la paleta y la configuración del usuario prevalece sobre ambas.

`common.sh` comprueba si alguna fuente es más reciente que el fichero compilado y, cuando es necesario, provoca su
regeneración automática.

Los scripts consumen la configuración mediante arrays asociativos de Bash:

```bash
${DEVDASH_CONF[seccion.clave]}
${DEVDASH_COLOR[accent]}
```

Para la salida de terminal existen variables de color ya formateadas, como `$c_green`, `$c_dim` y `$c_reset`.

La configuración compilada se almacena en `$XDG_RUNTIME_DIR`, por lo que es temporal y puede regenerarse sin modificar
los ficheros de configuración originales.

### 6.7. Consideraciones de rendimiento

El monitor ejecuta operaciones periódicas, por lo que el diseño prioriza reducir la creación de procesos y reutilizar
resultados:

- **Builtins de Bash:** se utilizan operaciones internas como `read` para leer ficheros, `printf '%(%s)T'` para obtener
  marcas de tiempo y `sleep` sin procesos para las esperas, evitando procesos externos en los bucles calientes.
- **Cachés con TTL:** `devdash_cache NOMBRE SEGUNDOS comando` permite compartir resultados durante un intervalo
  definido. Por ejemplo, las pestañas reutilizan una misma instantánea de `docker ps` mediante `devdash_docker_ps`.
- **Escritura atómica:** `devdash_write` evita que los consumidores lean ficheros parcialmente escritos.
- **Actualización bajo demanda:** las vistas que no están visibles no se refrescan.
- **Comparación antes de recargar:** las listas solo se actualizan cuando detectan cambios relevantes.
- **Teclas de movimiento sin procesos:** en el árbol, el monitor y el personalizador, `j`, `k`, `g` y `G` (y `J`, `K`
  en el monitor) son acciones nativas de fzf. Al abrir el filtro con `/` se desactivan (`unbind`) para que se
  escriban, y `Esc` las vuelve a activar (`rebind`). La selección del árbol se guarda en línea, sin lanzar el script.
- **Puertos desde `/proc`:** los puertos en escucha se leen de `/proc/net/tcp*` con builtins
  (`devdash_listening_set`). `ss -p`, que recorre todos los procesos, solo se ejecuta cuando cambia el conjunto de
  puertos o cada 30 segundos.
- **`docker ps` por eventos:** mientras `devdash-notify` escucha `docker events`, invalida la instantánea en cada
  cambio de un contenedor (`devdash_docker_changed`) y la instantánea dura 30 segundos. Sin el notificador
  (`notifications = no`) caduca a los 3 segundos.
- **Vista previa ligera:** `devdash-preview` usa expansiones de Bash en lugar de `basename`, `dirname`, `stat`,
  `numfmt` o `date`. Hace una sola llamada a git para la rama y el estado, y no consulta `file` para las extensiones de
  texto conocidas.

Estas medidas reducen el trabajo redundante y mantienen la interfaz operativa sin necesidad de reconstruir
continuamente sus paneles.

---

## 7. Desarrollo y mantenimiento

### 7.1. Flujo de trabajo recomendado

El repositorio contiene la fuente de verdad del proyecto. El flujo de modificación recomendado es:

1. Editar los ficheros del repositorio, no los instalados en `~/.local/bin` o `~/.local/lib/devdash`.
2. Validar la sintaxis de los scripts.
3. Ejecutar las pruebas en un entorno aislado, siguiendo el procedimiento de la [sección 8](#8-pruebas-aisladas).
4. Instalar la versión validada mediante `./install.sh`.
5. Volver a abrir el dashboard para cargar la versión actualizada.

Para comprobar la sintaxis de los scripts Bash:

```bash
for f in bin/* lib/devdash/*.sh; do
    bash -n "$f"
done
```

Cuando esté disponible, también se recomienda ejecutar ShellCheck.

Si se editan directamente los scripts instalados para iterar con rapidez, los cambios deben copiarse después al
repositorio: la siguiente ejecución del instalador los sustituirá.

Cuando solo se modifican scripts de paneles, `devdash-config --apply` puede reiniciarlos sin necesidad de cerrar la
sesión completa.

### 7.2. Convenciones de implementación

- **Compatibilidad:** los scripts se desarrollan para Bash 5 o superior.
- **Resolución de rutas:** cada script carga `common.sh` utilizando una ruta relativa a su propia ubicación, de modo
  que no depende de rutas absolutas ni del directorio desde el que se ejecuta:

  ```bash
  source "${BASH_SOURCE[0]%/*}/../lib/devdash/common.sh"
  ```

- **Documentación:** cada script incluye una cabecera que describe su finalidad y sus opciones, como `--list` o
  `--preview`.
- **Estilo de comentarios:** los comentarios se escriben en minúscula y sin punto final.
- **Bucles de refresco:** se evitan procesos externos en los bucles calientes. Se deben reutilizar los helpers de
  `common.sh`, especialmente `devdash_read`, `devdash_write`, `devdash_cache` y `devdash_sleep`.
- **Formato de las filas de fzf:** las filas siguen el esquema `id<TAB>tipo<TAB>...<TAB>texto coloreado`. `fzf`
  presenta únicamente la última columna mediante `--with-nth`, mientras que las acciones consumen los campos con
  `{1}`, `{2}`, etc.
- **Campos vacíos:** cuando los campos pueden estar vacíos, se utiliza `\x1f` como separador en lugar del tabulador.
  Esto evita que `read` colapse campos vacíos consecutivos.

### 7.3. Recetas de extensión

#### Añadir un tema incluido

1. Crear `lib/devdash/themes/<nombre>.conf`.
2. Definir los colores de la sección `[theme]`.
3. El personalizador y `devdash-config --check` detectarán el nuevo tema automáticamente.

#### Añadir un ajuste de configuración

1. Declarar el ajuste y su comentario en `lib/devdash/defaults.conf`.
2. Consumirlo desde el script mediante `${DEVDASH_CONF[seccion.clave]}` o los helpers `devdash_conf_on` y
   `devdash_conf_words`.
3. Para mostrarlo en el personalizador, añadir una entrada a `ROWS` en `bin/devdash-customize`, con el formato
   `"seccion.clave|tipo|descripción"`.
4. Si el valor requiere restricciones, incorporar su validación en `check()` de `bin/devdash-config`.

Los tipos disponibles para el personalizador son `choice:a,b`, `yesno`, `color`, `words:a,b,c`, `width`, `number`,
`key`, `dir` y `text`.

#### Añadir una acción con tecla configurable

1. Añadir la acción al mapa `ACTIONS` de `bin/devdash-config`, asociándola al comando tmux correspondiente. Por
   ejemplo:

   ```bash
   [mi_accion]="run-shell '$DEVDASH_BIN/devdash-switch --algo'"
   ```

2. Definir su tecla predeterminada en `[keys]` o `[prefix-keys]` de `defaults.conf`.
3. Añadir la entrada correspondiente a `ROWS` en el personalizador.
4. Incorporar la acción a `devdash-help` para que aparezca en la ayuda contextual.

#### Añadir una pestaña al monitor

Como ejemplo, se considera una nueva pestaña denominada `redis`.

1. Crear `bin/devdash-redis` e implementar, como mínimo, las opciones `--list` y `--preview ID`.
2. En `bin/devdash-monitor`:
   - Añadir la pestaña a `ALL_TABS`.
   - Incorporar su tratamiento en `list_objects()`, adaptando las columnas al formato `pestaña id tipo a b texto`.
   - Añadir su contador en `summary()`.
   - Definir sus teclas en `tab_keys()`.
   - Implementar la vista previa en `preview_object()`.
   - Implementar las acciones en `object_action()`, siguiendo el patrón `redis:tipo:tecla`.
   - Si introduce nuevas teclas alfabéticas, incorporarlas a `LETTERS`.
3. Añadir la pestaña a los valores admitidos de `monitor.tabs` en `check()` de `devdash-config`, a `ROWS` del
   personalizador y a `defaults.conf`.
4. Si necesita una acción con prefijo, añadirla a `ACTIONS` y a `[prefix-keys]`.

#### Añadir un elemento a la barra superior

1. Implementar el elemento en `item_left()` o `item_right()` de `bin/devdash-bar`.
2. Imprimir estilos de tmux (`#[fg=...]`), no secuencias de escape de terminal.
3. Añadir el nombre del elemento a la lista `words:` correspondiente de `bar.left` o `bar.right` en el personalizador.

#### Añadir un panel

1. En `lib/devdash/panes.sh`, incorporar el panel a:
   - `devdash_pane_names()`, condicionado a un ajuste si es opcional.
   - `devdash_pane_command()`, que define el comando de ejecución.
   - `devdash_pane_spec()`, que determina el lado, la etiqueta, las pestañas vecinas y las teclas.
2. En `bin/devdash-switch`, definir cuándo se muestra mediante `wanted` y `show` y, si tiene anchura propia,
   incorporarlo a `layout()`.
3. En `devdash-config apply()`, implementar su creación o eliminación cuando dependa de un ajuste.

### 7.4. Imagen del README

La imagen de la cabecera es una maqueta con datos inventados. Se genera con `docs/dashboard.py`, que dibuja
`docs/dashboard.svg` sobre una rejilla de caracteres con los colores del tema `hacker`. El PNG es un render del SVG:

```bash
python3 docs/dashboard.py
google-chrome --headless=new --hide-scrollbars --force-device-scale-factor=2 \
    --window-size=1292,655 --screenshot="$PWD/docs/dashboard.png" "file://$PWD/docs/dashboard.svg"
```

---

## 8. Pruebas aisladas

Los scripts de DevDash pueden actuar sobre el servidor tmux indicado por el entorno de ejecución. Si se ejecutan desde
dentro del dashboard habitual, pueden modificar la sesión real.

Por este motivo, las modificaciones deben probarse en un entorno aislado que utilice directorios temporales, una
configuración independiente y un socket tmux distinto.

### 8.1. Preparar el entorno

Desde el directorio raíz del repositorio:

```bash
T=$(mktemp -d)
mkdir -p "$T/run"
chmod 700 "$T/run"

cat > "$T/env.sh" <<EOF
unset TMUX TMUX_PANE
export XDG_RUNTIME_DIR=$T/run
export XDG_STATE_HOME=$T/state
export DEVDASH_CONFIG=$T/config
export DEVDASH_TMUX_SOCKET=devdash-test
export DEVDASH_NO_NOTIFY=1
EOF
```

Estas variables aíslan los principales recursos de ejecución:

| Variable              | Propósito                                                                                       |
|-----------------------|-------------------------------------------------------------------------------------------------|
| `TMUX` y `TMUX_PANE`  | Se eliminan para impedir que los scripts detecten y utilicen el tmux desde el que se lanza la prueba. |
| `XDG_RUNTIME_DIR`     | Separa las cachés y los ficheros de configuración generados.                                    |
| `XDG_STATE_HOME`      | Separa el estado persistente.                                                                   |
| `DEVDASH_CONFIG`      | Utiliza un fichero de configuración independiente.                                              |
| `DEVDASH_TMUX_SOCKET` | Selecciona un servidor tmux de pruebas.                                                         |
| `DEVDASH_NO_NOTIFY`   | Desactiva las notificaciones de escritorio.                                                     |

### 8.2. Inicializar la configuración de pruebas

La configuración debe generarse antes de iniciar el dashboard:

```bash
(
    source "$T/env.sh"
    ./bin/devdash-config --init
    ./bin/devdash-config --set theme.terminal no
)
```

Desactivar `theme.terminal` evita que la prueba modifique el perfil real de Tilix.

### 8.3. Iniciar el dashboard aislado

Para poder inspeccionar la interfaz y enviarle teclas, se puede ejecutar el dashboard de pruebas dentro de un segundo
servidor tmux:

```bash
tmux -L devdash-outer -f /dev/null new-session -d \
    -s outer -x 200 -y 50 \
    "bash -c 'source $T/env.sh; exec $PWD/bin/devdash-tmux $PWD'"
```

Conecta la terminal al servidor externo:

```bash
tmux -L devdash-outer attach
```

Para salir de la sesión externa sin finalizarla, utiliza `Ctrl+B` y después `d`.

También es posible enviar teclas y capturar la pantalla desde otra terminal:

```bash
tmux -L devdash-outer send-keys -t outer M-,
tmux -L devdash-outer capture-pane -p -t outer
```

### 8.4. Finalizar el entorno de pruebas

Cuando terminen las pruebas:

```bash
tmux -L devdash-test kill-server
tmux -L devdash-outer kill-server
rm -rf "$T"
```

### 8.5. Probar el instalador con un HOME temporal

Para verificar el instalador sin modificar la instalación real, utiliza un `HOME` temporal y omite las operaciones que
dependen de Tilix y GNOME:

```bash
H=$(mktemp -d)

env -u TMUX -u TMUX_PANE -u ZDOTDIR \
    -u DEVDASH_CONFIG -u XDG_STATE_HOME \
    HOME="$H" \
    XDG_RUNTIME_DIR="$H" \
    DEVDASH_TMUX_SOCKET=devdash-test \
    ./install.sh --no-tilix --no-shortcut
```

> **Importante:** no se debe probar el lanzador `devdash` desde este entorno. Tilix utiliza una instancia de aplicación
> compartida: la nueva ventana puede ser abierta por el proceso de Tilix que ya está en ejecución, con su propio
> entorno, y terminar conectándose al dashboard real. Para validar el funcionamiento de la interfaz, utiliza
> `devdash-tmux` directamente, como se describe en esta sección.

---

## 9. Solución de problemas

| Síntoma                                       | Causa probable y resolución                                                                                                                              |
|-----------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------|
| Los cambios no aparecen después de reinstalar | El dashboard puede seguir ejecutando la versión anterior. Finaliza el servidor con `tmux -L devdash kill-server` y vuelve a abrirlo.                       |
| Un cambio en `devdash.conf` no se aplica      | Ejecuta `devdash-config --apply`. Si persiste el problema, utiliza `devdash-config --check` para identificar valores inválidos; los valores no válidos se ignoran. |
| Una tecla no responde                         | Comprueba con `devdash-config --check` que no esté duplicada o mal escrita. Verifica también que la terminal o el escritorio no capture la combinación antes de que llegue a tmux, especialmente `Alt+F1` a `Alt+F12`. |
| El árbol no sigue el directorio de la shell   | Comprueba que `devdash.zsh` se carga desde `~/.zshrc` y que la shell utilizada es zsh.                                                                    |
| Los colores son incorrectos o apagados        | Verifica que la terminal soporte truecolor. En Tilix, comprueba que exista el perfil `DevDash` mediante `dconf dump /com/gexperts/Tilix/profiles/`.       |
| btop aparece recortado                        | La vista necesita aproximadamente 80 columnas. Aumenta `layout.system_width`.                                                                             |
| El monitor no se actualiza                    | El refresco solo se ejecuta cuando el monitor está visible. Pulsa `r` para forzar una actualización. Si el panel ha quedado bloqueado, ejecuta `devdash-config --apply` para reiniciar los paneles. |
| `Ctrl+Alt+T` abre la terminal habitual        | Existe un conflicto de atajos en GNOME. Revisa **Configuración > Teclado > Atajos personalizados**.                                                       |
| Se desea reiniciar el estado de la sesión     | Elimina `~/.local/state/devdash/` y vuelve a abrir DevDash. La configuración de usuario se conserva.                                                      |
| Se desea volver a una versión anterior        | Recupera los ficheros de la copia correspondiente en `~/.local/share/devdash/backup-<fecha>/` y restáuralos en `~/.local/bin/` y `~/.local/lib/devdash/`. |

---

## Licencia

MIT License
