# MacFileExplorer

Un explorador de archivos nativo, ágil y moderno para macOS, inspirado en la practicidad y flujo de trabajo de Windows 11 Explorer combinado con la potencia de macOS.

![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-blue?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)
![Architecture](https://img.shields.io/badge/Architecture-Universal%20(Apple%20Silicon%20%2B%20Intel)-brightgreen)
![Release](https://img.shields.io/badge/Release-v5.1.0-blueviolet)
[![Downloads](https://img.shields.io/github/downloads/romeroluisjavier/MacFileExplorer/total?label=Downloads&color=0071E3)](https://github.com/romeroluisjavier/MacFileExplorer/releases)
[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20me%20(Optional%20Tip)-F57373?logo=ko-fi&logoColor=white)](https://ko-fi.com/luisjavierromero)

🌐 **Sitio web oficial con demos en vivo e instalación paso a paso:** [romeroluisjavier.github.io/MacFileExplorer](https://romeroluisjavier.github.io/MacFileExplorer/) · ✨ **[Guía de Animaciones de Escritorio (15 videos reales)](https://romeroluisjavier.github.io/MacFileExplorer/animations.html)**

---

## ☕ Support me *(100% Free · Propina opcional)*

<table>
  <tr>
    <td>
      <strong>MacFileExplorer es y seguirá siendo 100% gratis, libre de anuncios y sin funciones bloqueadas.</strong><br/><br/>
      Si la app te ahorra tiempo todos los días y querés darme una mano para seguir mejorándola, podés dejarme una <strong>propina opcional</strong> invitándome un café en Ko-fi o escaneando el código QR desde tu celular.<br/><br/>
      <em>MacFileExplorer is 100% free and ad-free forever. Ko-fi is purely an optional tip if you'd like to support ongoing development.</em><br/><br/>
      <a href="https://ko-fi.com/luisjavierromero" target="_blank">
        <img src="https://img.shields.io/badge/☕%20Support%20me%20on%20Ko--fi-ko--fi.com%2Fluisjavierromero-F57373?style=for-the-badge" alt="Support me on Ko-fi" />
      </a>
    </td>
    <td align="center" width="185">
      <a href="https://ko-fi.com/luisjavierromero" target="_blank">
        <img src="./GithubPages/assets/kofi-qr.png" width="164" alt="Ko-fi QR Code" />
      </a><br/>
      <sub>Escaneá el QR · Scan QR</sub>
    </td>
  </tr>
</table>

---

## ✨ Novedades recientes (v5.1.0)

- **Doble panel (Split View), Vista previa lateral y Plantillas en «+ Nuevo»:** trabajá con dos carpetas lado a lado con scroll horizontal sincronizado, activá el panel lateral derecho y creá documentos Word, Excel, PowerPoint, Markdown o carpetas de proyecto en 1 clic.
- **Comparador de carpetas y Comparador Visual KDiff:** compará y sincronizá carpetas, o compará dos documentos lado a lado en una ventana redimensionable con flechas de merge (`A ↔ B`) y guardado directo.
- **Analizador visual de disco (DaisyDisk), Limpiador y Salud del Mac:** mapa radial 360°, Top 100 archivos pesados/olvidados, limpiador seguro de cachés, Papelera inteligente (+30 días) y monitor de CPU/RAM/disco/temperatura.
- **Organizador de Barra de Menús, Temas Visuales y Modo Privacidad (1 Clic):** divisor `|` en la barra superior con configuración por pantalla, espaciado de íconos, temas completos (Mica, Liquid Glass, OLED negro, Pastel) y acceso directo desde el Tray Icon.
- **Office, PDF y Multimedia Pro:** fórmulas en vivo (`SUM`, `AVERAGE`, `IF`, `VLOOKUP`, `$A$1`), exportación PDF paginada, censura real en PDF (aplanado permanente), compresor por tamaño objetivo (MB), extractor de audio (M4A/WAV) y transcripción local (`.txt`/`.srt`).
- **Notch, Animaciones y Menú Contextual:** Pomodoro y Espejo de cámara en el Notch, 4 escenas nuevas (*Aquarium*, *Window Cat*, *Fireworks*, *Music-Reactive*), mover Desktop Toys con clic derecho y modo *Simplified / Advanced Context Menu*.

### Versión anterior (v5.0.0)

- ✨ **Animaciones de escritorio con física simulada (`Ver → Animaciones`)**: 13 escenas climáticas (nieve, hojas de otoño, pétalos de sakura, lluvia, tormenta, meteoritos, aurora boreal, confeti, luciérnagas, Matrix, niebla, nubes y cielo despejado) con acumulación gradual sobre tus ventanas que cae al agitarlas de lado a lado o barrerlas con el mouse, guirnaldas de luces en ventanas y estelas en el cursor (con encendido independiente). 👉 [Mirá los 15 videos reales (5 de 30s + 10 clips rápidos de 10s) y capturas en `animations.html`](https://romeroluisjavier.github.io/MacFileExplorer/animations.html).
- 🏎️ **Fórmula 1 con choques explosivos y Meteoritos con rotura de vidrio/LCD**: autos de Fórmula 1 que corren, saltan desde ventanas y explotan en ruedas y chispas al chocar contra otras ventanas; y meteoritos que dejan 4 tipos realistas de grietas en ventanas o en el monitor (con mancha oscura de tinta LCD y la clásica línea vertical de píxeles verdes de monitor roto).
- 🚢 **6 Adornos interactivos de escritorio + Barco de contenedores y selector de monitor**: elegí en qué monitor aparecen tus adornos (Pino, Cabaña, Farol, Zorro curioso, Muñeco de nieve y el nuevo Barco de contenedores donde podés arrastrar, empujar o romper los contenedores según la velocidad del mouse).
- ✂️ **Recorte visual interactivo de PNG e imágenes**: arrastrá 8 manijas directamente sobre la imagen con regla de tercios, proporciones fijas (`Libre`, `1:1`, `16:9`, `4:3`, `3:2`, `9:16`, `4:5`), formas (`Rectángulo`, `Esquinas redondeadas` o `Círculo/Óvalo` manteniendo transparencia PNG), coordenadas exactas y **Auto PNG** en 1 clic.
- 🎬 **Mejoras multimedia, discos y estabilidad**: barra de fotogramas con marcas amarillas arrastrables en «Recortar video…», conversión nativa de videos `.ts` / `.m2ts` / `.mts` a MP4 desde Acciones rápidas, Propiedades instantáneas de discos con barra de almacenamiento de macOS, corrección de estabilidad al cerrar/abrir la tapa del MacBook y log rotativo (máx. 2 MB) en las 4 apps.

---

## ✨ Funcionalidades principales

- 🗂️ **Navegación por pestañas y barra híbrida**:
  - `Cmd + T`: abre una nueva pestaña de carpetas en la misma ubicación; `Cmd + Shift + T` cierra la pestaña activa.
  - Barra de direcciones híbrida (**Breadcrumb + Path Bar**) con segmentos clicables, submenús de subcarpetas en los `>` y edición directa de rutas (`Cmd + L` o clic en la barra/segmento actual).
  - Recordar carpetas, pestañas abiertas y sesiones de Google al relanzar la app.
- 🖱️ **Navegación con ratón (Logitech MX Master 3 y botones laterales)**:
  - Soporte out-of-the-box para botones laterales **Atrás** y **Adelante** vía eventos `.swipe` de Logi Options+, clics laterales estándar y trackpad tanto en carpetas como en pestañas web, más menú **Ir** (`⌘[` / `⌘]`).
- 🎨 **Quick Actions y utilidades multimedia (Clic derecho)**:
  - **Eliminar fondo (PNG transparente)** con Vision nativo.
  - **Limpiar metadatos (Privacy Stripper)** para fotos, videos y PDFs (elimina GPS, cámara, autor).
  - **Conversión y edición rápida**: convertir imágenes a JPG/PNG (calidad, DPI, ancho o MB máximo), rotar 90°/180°, convertir MOV a MP4, recortar video (*Trim*) y silenciar audio.
  - **Compresión y extracción multipropósito**: comprimir a `.zip`, `.tar.gz` o `.7z` y extraer `.zip`, `.7z`, `.tar.gz` y `.rar`.
  - **Renombrado masivo**: al renombrar varios elementos juntos, soporta Regex, numeración secuencial y fechas EXIF con vista previa y `Cmd + Z`.
- 🔍 **Productividad y gestión de archivos**:
  - **Buscador avanzado** (tipo, extensión, tamaño, subcarpetas y contenido/PDF/OCR) y carpeta virtual **Modificados hoy (24h)** en Acceso rápido.
  - **Buscador de archivos duplicados** desde *Archivo → Buscar archivos duplicados…* con pre-selección de copias y acciones (Papelera, Eliminar permanentemente o Seleccionar).
  - **Cola de transferencias (> 1 GB)**: progreso integrado en la barra inferior con pausa, reanudación y cancelación para copias/movimientos pesados.
  - **Columnas redimensionables** en vista Detalles con cursor nativo de ajuste horizontal y ordenamiento consistente del menú contextual.
- 📋 **Historial del Portapapeles estilo Maccy e icono en barra de menús (Tray Icon)**:
  - Menú **Portapapeles**, panel lateral y desplegable global `Ctrl + Cmd + V` (texto, enlaces, archivos e imágenes) con atajos personalizables e icono rápido en la barra superior de macOS.
- 💬 **Integración con Gemini y Slack**:
  - **Añadir a Gemini** y **Añadir a Slack** desde el menú contextual, **Abrir Terminal aquí...**, y visor de **Propiedades (`⌘I`)** con metadatos técnicos **EXIF / multimedia**.
- 👁️ **Vista Rápida enriquecida (`Espacio`)**:
  - Ventana flotante movible y redimensionable para archivos, Markdown completo, JSON colapsable/texto plano, código con números de línea y propiedades de carpetas.
- ↩️ **Deshacer / Rehacer (`Cmd + Z` / `Cmd + Shift + Z`)** y monitoreo en vivo de carpetas.

---

## 📥 Cómo descargar y usar (Paso a paso)

### 1. Descargar el instalador
Descarga la versión más reciente en formato `.dmg` directamente desde GitHub Releases:
- 👉 **[Descargar MacFileExplorer-5.1.0.dmg](https://github.com/romeroluisjavier/MacFileExplorer/releases/download/v5.1.0/MacFileExplorer-5.1.0.dmg)** *(también disponible en [GitHub Releases](https://github.com/romeroluisjavier/MacFileExplorer/releases) y en [`releases/README.md`](./releases/README.md))*

---

### 2. Instalación en tu Mac
1. Haz doble clic en el archivo descargado **`MacFileExplorer-5.1.0.dmg`**.
2. Arrastra **MacFileExplorer** (y las apps **MacDocs**, **MacSheets** y **MacSlides**, o ejecutá `Instalar MacFileExplorer.command`) a la carpeta **Applications** (Aplicaciones).

---

### 3. Primer inicio (Software independiente)
Al no estar firmado mediante una suscripción de pago de Apple Developer Program, macOS mostrará la advertencia estándar de Gatekeeper la primera vez que lo abras.

**Para abrirlo en 2 clics:**
1. Ve a tu carpeta **Aplicaciones**.
2. Haz **clic derecho** (o `Control + Clic`) sobre **MacFileExplorer** y selecciona **Abrir** (*Open*).
3. En la ventana emergente que pregunta si estás seguro, haz clic en **Abrir** (*Open*).

> **Alternativa rápida por Terminal (si lo prefieres):**
> ```bash
> xattr -cr /Applications/MacFileExplorer.app
> ```

¡Listo! A partir de ese momento podrás abrir `MacFileExplorer` normalmente desde el Launchpad, Spotlight o el Dock, y usar **Buscar actualizaciones** (*Check Upgrades*) para descargar futuras versiones automáticamente desde GitHub.

---

## ⌨️ Atajos de teclado esenciales

| Atajo | Acción |
| :--- | :--- |
| <kbd>Cmd</kbd> + <kbd>L</kbd> *(o clic en barra/segmento actual)* | Editar barra de direcciones (escribir o pegar ruta) |
| <kbd>Cmd</kbd> + <kbd>T</kbd> / <kbd>Cmd</kbd> + <kbd>Shift</kbd> + <kbd>T</kbd> | Nueva pestaña / Cerrar pestaña actual |
| <kbd>Cmd</kbd> + <kbd>[</kbd> / <kbd>Cmd</kbd> + <kbd>]</kbd> *(o botones laterales del ratón)* | Ir atrás / adelante en el historial |
| <kbd>Espacio</kbd> | Vista Rápida (Quick Look / Markdown / JSON / Código / Propiedades) |
| <kbd>Cmd</kbd> + <kbd>I</kbd> | Ver Propiedades y metadatos EXIF / multimedia |
| <kbd>F2</kbd> o <kbd>Enter</kbd> | Renombrar (individual o masivo con Regex/EXIF) |
| <kbd>Ctrl</kbd> + <kbd>Cmd</kbd> + <kbd>V</kbd> | Desplegable rápido del Historial del Portapapeles |
| <kbd>Cmd</kbd> + <kbd>Z</kbd> / <kbd>Cmd</kbd> + <kbd>Shift</kbd> + <kbd>Z</kbd> | Deshacer / Rehacer última acción |
| <kbd>Cmd</kbd> + <kbd>C</kbd> / <kbd>Cmd</kbd> + <kbd>V</kbd> / <kbd>Cmd</kbd> + <kbd>X</kbd> | Copiar / Pegar / Cortar |
| <kbd>Cmd</kbd> + <kbd>Borrar</kbd> / <kbd>Shift</kbd> + <kbd>Borrar</kbd> | Mover a Papelera / Eliminar permanentemente |
| <kbd>Cmd</kbd> + <kbd>Shift</kbd> + <kbd>B</kbd> | Mostrar / ocultar barra de marcadores |
| <kbd>Cmd</kbd> + <kbd>Shift</kbd> + <kbd>.</kbd> | Mostrar / ocultar archivos ocultos |

---

## 🛠️ Compilación desde código fuente (Opcional para desarrolladores)

```bash
# Clonar el repositorio
git clone https://github.com/romeroluisjavier/MacFileExplorer.git
cd MacFileExplorer

# Compilar y ejecutar la versión de depuración
./run.sh

# O generar el paquete Release universal (.app + .dmg)
./package_release.sh
```

---

## 📄 Licencia

Desarrollado por [Luis Javier Romero](https://github.com/romeroluisjavier).
Uso libre bajo los términos del proyecto.
