# ZX Developer

Entorno de desarrollo para **ZX Spectrum 48K** escrito en C# / .NET 10. El proyecto combina una librería de emulación y herramientas para Sinclair BASIC/Z80 con una interfaz gráfica (WPF) orientada a editar, compilar y ejecutar programas de Spectrum.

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

## Estructura del repositorio

```text
.
├── Directory.Build.props          # Metadatos compartidos (versión, producto, copyright)
├── ZxDeveloper.sln                # Solución .NET
├── roms/                          # ROM(s) del Spectrum (la ROM 48K se embebe en Core)
├── installer/                     # Instalador WiX 5: ZxDeveloper.Installer (.msi) y ZxDeveloper.Setup (.exe)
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

No se incluye un archivo de licencia en el repositorio en este momento. Si se va a publicar o distribuir, conviene añadir una licencia explícita.
