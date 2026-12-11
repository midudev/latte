<p align="center">
  <img src="media/icon.png" width="128" height="128" alt="Icono de Latte">
</p>

<h1 align="center">Latte</h1>

<p align="center">
  Mantén tu Mac despierto, con estilo.<br>
  Una app de la barra de menús para macOS 26, en SwiftUI nativo con Liquid Glass.
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Español</b>
</p>

<p align="center">
  <a href="media/latte-demo.mp4"><img src="media/poster.png" width="720" alt="Fotograma del vídeo de Latte: los dos modos, con el panel en modo OLED"></a><br>
  <sub>▶ <a href="media/latte-demo.mp4">Ver el vídeo</a> (0:46, en inglés)</sub>
</p>

## Qué hace

Pulsa la taza de la barra de menús y tu Mac no se duerme. Tú eliges cuánto tiempo y cómo:

| | Reposo del Mac | Salvapantallas | Pantalla |
| --- | --- | --- | --- |
| **Pantalla encendida** | Bloqueado | Bloqueado | Siempre encendida |
| **Modo OLED** | Bloqueado | Funciona | Se apaga cuando lo diga macOS |

El **modo OLED** es para descargas, compilaciones, renders o música: el Mac sigue trabajando mientras la pantalla descansa, sin marcas en los paneles OLED.

<p align="center">
  <img src="media/panels.png" width="640" alt="El panel de Latte con la pantalla encendida y en modo OLED">
</p>

- **Duraciones rápidas**: sin límite, de 15 min a 8 h, «hasta las…» y +15 min para alargar.
- **Tiempo restante** en el dial y junto al icono de la barra de menús.
- **Atajo global** (⌃⌥⌘L) desde cualquier app, sin permisos de accesibilidad.
- **Automático** mientras estén abiertas las apps que elijas: Keynote, Zoom, OBS…
- **Mientras Claude trabaja**: detecta Claude Code (terminal o app) y las respuestas de la app de Claude, y te ofrece mantener el Mac despierto hasta que termine, más 15 min por si acaso. O se activa solo, si lo prefieres.
- **Batería baja**: se pausa por debajo del 20 % y te avisa.
- **Ligera**: 0 % de CPU en reposo y unos 13 MB de memoria.
- **En español e inglés**, según el idioma del sistema.

Por dentro usa las mismas aserciones de IOKit que `caffeinate` (compruébalo con `pmset -g assertions`).

## Instalar

Descarga el DMG de la [última versión](https://github.com/midudev/latte/releases/latest), ábrelo y arrastra Latte a Aplicaciones. Necesitas macOS 26, en Apple silicon o Intel.

Para compilarla tú necesitas Xcode 26: `make install` la compila, la copia a `/Applications`, la abre y la añade a los ítems de inicio de sesión.

<sub>La música del vídeo usa muestras de VCSL (CC0) y de FluidR3_GM, de Frank Wen (CC BY 3.0).</sub>
