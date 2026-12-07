# ☕️ Latte

Mantén tu Mac despierto, con estilo. Una alternativa a Caffeine para la barra de menús, escrita en SwiftUI nativo con Liquid Glass (macOS 26+).

## Dos modos

| Modo | Reposo del Mac | Salvapantallas | Pantalla |
| --- | --- | --- | --- |
| **Pantalla encendida** (el clásico) | ❌ Bloqueado | ❌ Bloqueado | Siempre encendida |
| **Modo OLED** | ❌ Bloqueado | ✅ Funciona | Se apaga cuando lo diga macOS (opcional: mantenerla encendida) |

El **modo OLED** es ideal para descargas, compilaciones, renders o música en segundo plano: el Mac sigue trabajando, pero la pantalla descansa con el salvapantallas o se apaga, sin marcas en paneles OLED.

En modo OLED puedes elegir:

- **Cuándo empieza el salvapantallas**: el tiempo de macOS o uno propio (30 s – 30 min). Con un tiempo propio, Latte mantiene la pantalla hasta ese momento, lanza el salvapantallas y luego deja que macOS apague la pantalla.
- **Mantener la pantalla encendida**: para salvapantallas tipo «ambiente» o reloj que quieres ver todo el rato.
- **Iniciar el salvapantallas ahora**, desde el panel.

Por dentro usa las mismas aserciones de IOKit que `caffeinate`:

- Pantalla encendida → `PreventUserIdleSystemSleep` + `PreventUserIdleDisplaySleep`
- Modo OLED → solo `PreventUserIdleSystemSleep` (y `PreventUserIdleDisplaySleep` únicamente cuando hace falta)

Compruébalo con `pmset -g assertions`.

## Otras mejoras

- **Panel con Liquid Glass** bajo el icono (estilo Centro de Control): dial con anillo de progreso y cuenta atrás.
- **Duraciones rápidas**: ∞, 15 min, 30 min, 1 h, 2 h, 4 h, 8 h, «hasta las…» y +15 min para alargar.
- **Tiempo restante en la barra de menús** (opcional).
- **Clic configurable**: abre el panel o activa al momento. El clic derecho (o ⌥ + clic) hace lo contrario.
- **Atajo global** (por defecto ⌃⌥⌘L) con aviso flotante en pantalla, sin permisos de accesibilidad.
- **Automatización por apps**: se activa solo mientras estén abiertas Keynote, Zoom, Final Cut… Si lo desactivas a mano, respeta tu decisión hasta que cierres esas apps.
- **Batería baja**: se pausa por debajo de un umbral (20 % por defecto) y te avisa.
- **Abrir al iniciar sesión**, activar al abrir y notificación al terminar una sesión.

## Consumo

Latte está pensado para pasar el día abierto sin notarse:

- **0 % de CPU en reposo**, también con una sesión activa: no hay un reloj que se despierte cada segundo. Latte solo se despierta cuando algo cambia (fin de la sesión, el minuto de la barra de menús o el momento de lanzar el salvapantallas). Con el panel abierto, la cuenta atrás avanza a 1 Hz.
- **~13 MB de memoria** en reposo. El panel, los ajustes y el aviso flotante se crean al abrirlos y se liberan al cerrarlos (con un temporizador y no al acabar la animación, que no termina con la pantalla bloqueada).
- `Info.plist` activa `MallocSpaceEfficient` (vía `LSEnvironment`): el modo de malloc que prioriza la memoria. Unos 3 MB menos en reposo y unos 9 MB menos tras usar el panel, sin coste de CPU apreciable. macOS lo aplica al abrir la app desde Finder, Spotlight o el inicio de sesión; si una versión futura lo ignora, no pasa nada.
- Sin `NSPopover`, efectos ni transiciones de símbolo (ni siquiera la automática de SwiftUI al cambiar de icono), `Canvas` ni `TimelineView`: en macOS 26 cada uno arranca el renderizador Metal y reserva unos 250 MB de memoria gráfica. Tampoco usa `.numericText`, que añade unos 30 MB. Los iconos que cambian se sustituyen con un fundido (`.id` + `.transition(.opacity)`).
- Con el panel abierto y usándolo a fondo (modos, duraciones, +15 min), el pico ronda los 30-40 MB; al cerrarlo quedan unos 23 MB (2 MB de metadatos de Swift y cachés del sistema, el resto son páginas de malloc que macOS recupera si necesita memoria).
- Las apps disparadoras y la batería solo se vigilan si esas opciones están activadas.

Compruébalo con `footprint -p $(pgrep -x Latte)` y `top -pid $(pgrep -x Latte)`.

## Compilar

Requisitos: macOS 26 o posterior y Xcode 26 o posterior.

```sh
make build     # build/Latte.app (Release)
make run       # compila y abre
make install   # copia a /Applications, cierra Caffeine y la abre al iniciar sesión
make debug     # versión Debug con el panel abierto
```

O abre `Latte.xcodeproj` en Xcode y pulsa ⌘R. El proyecto se firma en local («Sign to Run Locally»); para distribuirlo, elige tu equipo en *Signing & Capabilities*.

### Argumentos de depuración (solo Debug)

`--activate[=min]`, `--mode=display|screenSaver`, `--show-panel`, `--show-settings=general|oled|automation|about`, `--show-hud`, `--close-after=<s>`.

## Estructura

```
Latte/
├── App/        Entrada de la app y AppDelegate
├── Model/      Ajustes, modelos y WakeController (el cerebro)
├── System/     IOKit (aserciones, batería, inactividad), salvapantallas, atajo, login, notificaciones
├── UI/         Barra de menús, panel, HUD y ventana de ajustes
├── AppIcon.icon   Icono en formato Icon Composer (Liquid Glass)
└── Assets.xcassets
Info.plist      Claves que se añaden al Info.plist generado (LSEnvironment)
```
