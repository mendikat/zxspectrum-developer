# ZX Developer

Entorno de desarrollo para **ZX Spectrum 48K** escrito en C# / .NET 10. El proyecto combina una librería de emulación y herramientas para Sinclair BASIC/Z80 con una interfaz gráfica (WPF) orientada a editar, compilar y ejecutar programas de Spectrum.

<p align="center">
  <a href="https://apps.microsoft.com/detail/9npj4q6qswlz?hl=es-ES&amp;gl=IE">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://get.microsoft.com/images/es%20light.svg">
      <img src="https://get.microsoft.com/images/es%20dark.svg" alt="Descargar ZX Developer en Microsoft Store" width="240">
    </picture>
  </a><br>
  <b><a href="https://apps.microsoft.com/detail/9npj4q6qswlz?hl=es-ES&amp;gl=IE">Descarga gratis ZX Developer en Microsoft Store</a></b>
</p>

![IDE de ZX Developer: editor de Sinclair BASIC a la izquierda y el Spectrum emulado ejecutando RATON.BAS a la derecha](docs/screenshot-01.png)

## Características

- **Emulación Spectrum 48K**: CPU Z80, bus/memoria, ULA básica, renderizado de pantalla, beeper, joystick e inyección de teclado.
- **Sinclair BASIC**: lexer, tokenizador/detokenizador, compilador, comprobación sintáctica, renumeración y utilidades de números/UDG.
- **Velocidad por programa**: una línea `REM @zxdev speed=2.5` (entero o decimal, de 0.1 a 10) hace que ese programa se ejecute con la CPU a esa velocidad; al terminar, el control de velocidad vuelve a donde estaba. En un Spectrum real es un REM normal. Fuera de x1 no hay sonido.
- **Z80 / código máquina**: ensamblador, desensamblador y cargador de código máquina.
- **Snapshots**: carga/gestión de formatos `.SNA` y `.Z80`.
- **Cintas**: abre archivos `.TAP` y `.TZX`; los bloques estándar se cargan al instante y los cargadores propios (turbo, protecciones) leen la señal de la cinta.
- **Comprimidos**: abre `.ZIP` con snapshots o cintas dentro (como los de las colecciones de juegos); si hay varios, deja elegir con la captura `.SCR` y las notas del zip como vista previa.
- **POKEs (trucos)**: *Ejecutar > Introducir POKEs* (F9) escribe POKEs en la memoria sin parar el juego, tecleados a mano (`POKE 35136,0`, `35136,0`, `#8940,0`) o elegidos de un fichero `.pok`.
- **Ayuda integrada**: referencia de BASIC embebida como recursos JSON en la librería.
- **IDE Windows (WPF)**: aplicación `ZxDeveloper` con editor AvalonEdit, reproducción de audio mediante NAudio y apertura de manuales PDF desde el menú de ayuda.
- **Pruebas automatizadas**: proyecto de tests con xUnit para `ZxSpectrum.Core`.

## Capturas

### Editor de gráficos UDG

Dibuja los gráficos definidos por el usuario (A–U), léelos del Spectrum y genera las líneas `DATA`/`POKE` en BASIC.

![Editor de gráficos UDG](docs/screenshot-02.png)

### Ensamblador Z80

Editor de ensamblador con listado, tabla de símbolos, desensamblador, estado de la CPU y generación de cargador BASIC.

![Ensamblador Z80](docs/screenshot-03.png)

### Teclado del Spectrum

Mapa del teclado del ZX Spectrum 48K con su equivalencia en el teclado del PC.

![Teclado del ZX Spectrum y su equivalencia en el PC](docs/screenshot-04.png)

### Referencia de BASIC

Ayuda integrada con sintaxis, descripción y ejemplos que se pueden probar directamente en el Spectrum.

![Referencia de Sinclair BASIC integrada](docs/screenshot-05.png)

## Juegos de ejemplo

La carpeta [`samples/`](samples/) trae estos juegos y algunos más, con su código fuente. Pulsa una captura para verla a tamaño completo.

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/bandero.png"><img src="docs/samples/bandero.png" alt="Captura de Banderomóvil" width="260"></a><br>
      <a href="samples/BANDERO"><b>Banderomóvil</b></a><br>
      <sub>Recoge las 10 banderas de cada ronda sin que te pillen ni se acabe la gasolina.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/huertix.png"><img src="docs/samples/huertix.png" alt="Captura de Huertix" width="260"></a><br>
      <a href="samples/HUERTIX"><b>Huertix</b></a><br>
      <sub>Llévate todas las verduras sin que te pillen el hortelano ni sus perros.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/goliat.png"><img src="docs/samples/goliat.png" alt="Captura de Goliat" width="260"></a><br>
      <a href="samples/GOLIAT"><b>Goliat</b></a><br>
      <sub>Plataformas: rescata a Ana del coloso de hierro de la fundición.</sub>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/golf.png"><img src="docs/samples/golf.png" alt="Captura de Golf" width="260"></a><br>
      <a href="samples/GOLF"><b>Golf</b></a><br>
      <sub>Campeonato de 18 hoyos.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/struggle.png"><img src="docs/samples/struggle.png" alt="Captura de Struggle" width="260"></a><br>
      <a href="samples/STRUGGLE"><b>Struggle</b></a><br>
      <sub>Cruza cinco zonas con tu nave y destruye la base de la sexta.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/ruta600.png"><img src="docs/samples/ruta600.png" alt="Captura de Ruta 600" width="260"></a><br>
      <a href="samples/RUTA600"><b>Ruta 600</b></a><br>
      <sub>Carretera en seis fases contra el reloj y con el depósito que se vacía.</sub>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/galaxians.png"><img src="docs/samples/galaxians.png" alt="Captura de Enjambre Estelar" width="260"></a><br>
      <a href="samples/GALAXIANS"><b>Enjambre Estelar</b></a><br>
      <sub>Matamarcianos con enemigos que se lanzan en picado.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/metamorphosis.png"><img src="docs/samples/metamorphosis.png" alt="Captura de Metamorphosis" width="260"></a><br>
      <a href="samples/METAMORPHOSIS"><b>Metamorphosis</b></a><br>
      <sub>Una nave madre siembra semillas de las que salen polillas.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/redmoon.png"><img src="docs/samples/redmoon.png" alt="Captura de Red Moon" width="260"></a><br>
      <a href="samples/REDMOON"><b>Red Moon</b></a><br>
      <sub>Matamarcianos de tres etapas.</sub>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/invasores.png"><img src="docs/samples/invasores.png" alt="Captura de Invasores" width="260"></a><br>
      <a href="samples/INVASORES"><b>Invasores</b></a><br>
      <sub>El matamarcianos clásico, con sus búnkeres.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/defcom.png"><img src="docs/samples/defcom.png" alt="Captura de Defcom One" width="260"></a><br>
      <a href="samples/DEFCOM"><b>Defcom One</b></a><br>
      <sub>Defiende seis ciudades de los misiles con tres bases.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/asteroides.png"><img src="docs/samples/asteroides.png" alt="Captura de Asteroides" width="260"></a><br>
      <a href="samples/ASTEROIDES"><b>Asteroides</b></a><br>
      <sub>Gira, acelera y dispara a las rocas; con hiperespacio para los apuros.</sub>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/panic.png"><img src="docs/samples/panic.png" alt="Captura de Terror Espacial" width="260"></a><br>
      <a href="samples/PANIC"><b>Terror Espacial</b></a><br>
      <sub>El astronauta no salta ni dispara: cava agujeros.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/monaco.png"><img src="docs/samples/monaco.png" alt="Captura de Monaco Sprint" width="260"></a><br>
      <a href="samples/MONACO"><b>Monaco Sprint</b></a><br>
      <sub>Come todos los puntos del circuito sin chocar de frente.</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/raton.png"><img src="docs/samples/raton.png" alt="Captura de Ratón Glotón" width="260"></a><br>
      <a href="samples/RATON"><b>Ratón Glotón</b></a><br>
      <sub>Laberinto escrito en Sinclair BASIC.</sub>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/samples/summit.png"><img src="docs/samples/summit.png" alt="Captura de Summit" width="260"></a><br>
      <a href="samples/SUMMIT"><b>Summit</b></a><br>
      <sub>Plataformas: corona seis cumbres entre osos, aludes, rayos y el yeti.</sub>
    </td>
  </tr>
</table>

## Estructura del repositorio

```text
.
├── LICENSE                        # Licencia MIT
├── Directory.Build.props          # Metadatos compartidos (versión, producto, copyright)
├── ZxDeveloper.sln                # Solución .NET
├── roms/                          # ROM(s) del Spectrum (la ROM 48K se embebe en Core)
├── installer/                     # Instalador WiX 5: ZxDeveloper.Installer (.msi) y ZxDeveloper.Setup (.exe); ZxDeveloper.Msix, paquete para Microsoft Store
├── samples/                       # Programas de ejemplo, una carpeta por juego con su .BAS y su .ASM (se distribuyen con el instalador)
├── manuals/ o src/ZxSpectrum.Ide/Manuales/  # Manuales PDF copiados junto al IDE
├── src/
│   ├── ZxSpectrum.Core/           # Librería principal (.NET 10)
│   │   ├── Asm/                   # Ensamblador, desensamblador, carga de código máquina
│   │   ├── Basic/                 # Compilador, tokenizer, lexer, sintaxis, renumeración
│   │   ├── Cpu/                   # Implementación Z80 e interfaz de bus
│   │   ├── Help/                  # Referencia BASIC en JSON (recursos embebidos)
│   │   ├── Machine/               # Spectrum 48K, pantalla, teclado, beeper, joystick
│   │   ├── Snapshots/             # Soporte SNA/Z80/SZX
│   │   └── Tapes/                 # Cintas TAP/TZX
│   └── ZxSpectrum.Ide/            # IDE WPF para Windows (.NET 10, WinExe)
└── tests/
    └── ZxSpectrum.Core.Tests/     # Tests xUnit
```

## Requisitos

- [SDK de .NET 10](https://dotnet.microsoft.com/)
- **Windows** para compilar/ejecutar `ZxSpectrum.Ide` (proyecto `net10.0-windows`, WPF).
- `ZxSpectrum.Core` es una librería `net10.0` y puede compilarse en entornos compatibles con .NET 10, aunque la aplicación gráfica es específica de Windows.

## Compilación

Desde la raíz del repositorio:

```bash
dotnet restore
dotnet build ZxDeveloper.sln
```

Para ejecutar el IDE en Windows:

```bash
dotnet run --project src/ZxSpectrum.Ide/ZxSpectrum.Ide.csproj
```

## Instalador

Desde la raíz del repositorio, en Windows:

```bash
dotnet build installer/ZxDeveloper.Setup -c Release
```

Publica la aplicación (`artifacts/publish/win-x64`), genera las imágenes y licencias del instalador y deja en `artifacts/installer`:

- `ZxDeveloper-<versión>-win-x64.msi`: el paquete de Windows Installer (necesita el runtime de escritorio de .NET 10).
- `ZxDeveloper-<versión>-setup.exe`: instala el runtime de .NET 10 si falta y luego abre el `.msi`. Es el que se distribuye.

La primera vez descarga el runtime de .NET 10 (unos 60 MB) en `installer/ZxDeveloper.Setup/obj/runtime`. La versión se toma de `Directory.Build.props`.

## Paquete para Microsoft Store

```bash
dotnet build installer/ZxDeveloper.Msix/ZxDeveloper.Msix.proj -c Release
```

Deja en `artifacts/installer` el paquete `ZxDeveloper-<versión>-x64.msix`, con .NET incluido. La identidad de la aplicación en Partner Center (*Administración de productos > Identidad del producto*) y su nombre reservado están en `installer/ZxDeveloper.Msix/Store.props`. El paquete va sin firmar: lo firma la Tienda.

Para probarlo en un PC con el modo de desarrollador de Windows activado:

```powershell
Add-AppxPackage -Register artifacts\publish\msix-x64\AppxManifest.xml
```

## Pruebas

```bash
dotnet test ZxDeveloper.sln
```

## Dependencias principales

- **ZxSpectrum.Core**: sin paquetes NuGet externos; embebe `roms/48.rom` y los JSON de ayuda.
- **ZxSpectrum.Ide**:
  - [AvalonEdit](https://github.com/icsharpcode/AvalonEdit) — editor de texto.
  - [NAudio.Core](https://github.com/naudio/NAudio) / [NAudio.WinMM](https://github.com/naudio/NAudio) — audio.
- **ZxSpectrum.Core.Tests**: xUnit, Microsoft.NET.Test.Sdk, coverlet.collector.

## Estado

Proyecto en desarrollo activo (versión actual definida en `Directory.Build.props`: `1.0.0`).

## Licencia

ZX Developer es software libre y se publica con la [licencia MIT](LICENSE), © 2026 Mendikat (Javier Urrutia). Puedes usarlo, copiarlo, modificarlo y distribuirlo, también con fines comerciales, siempre que conserves el aviso de copyright y el texto de la licencia. Se ofrece «tal cual», sin garantía. La licencia cubre también los juegos y programas de [`samples/`](samples/).

La licencia MIT **no se aplica** a este material de terceros, incluido en el repositorio y en los instaladores:

- **ROM del ZX Spectrum 48K** (`roms/48.rom`): © Amstrad, que permite distribuirla para su uso en emuladores.
- **Manuales originales del ZX Spectrum** (`src/ZxSpectrum.Ide/Manuales/`): pertenecen a sus titulares.

Las dependencias se rigen por sus propias licencias; AvalonEdit, NAudio y el SDK de Anthropic para .NET también usan la MIT. ZX Spectrum y Sinclair son marcas de sus respectivos propietarios.
