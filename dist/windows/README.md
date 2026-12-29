# Instalador de ApkDoc para Windows (x64)

Esta carpeta almacena el instalador nativo para **Windows 10 / 11 (64 bits)**:

- **`ApkDoc_Setup_v1.1.0.exe`**: Instalador oficial en español generado con **Inno Setup 6** desde GitHub Actions (`.github/workflows/build_windows.yml`).

## Cómo instalar en Windows
1. Descarga **`ApkDoc_Setup_v1.1.0.exe`** (desde esta carpeta en la rama `windows` o desde **Actions → Artifacts** en GitHub).
2. Haz doble clic para abrir el asistente de instalación (*Siguiente → Instalar*).
3. El instalador configura **ApkDoc** como aplicación nativa en Windows:
   - Crea acceso directo en el **Menú Inicio** y en el **Escritorio** con el ícono de **ApkDoc**.
   - Registra el programa en **Configuración → Aplicaciones instaladas** con desinstalador limpio.
   - Guarda tus módulos y archivos en `Documentos\ApkDoc\modulos\`.

*(Si Windows SmartScreen muestra un aviso la primera vez por ser un instalador privado sin certificado de pago, haz clic en **Más información → Ejecutar de todas formas**).*

## Generación manual en una PC con Windows
```powershell
flutter pub get
flutter build windows --release
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" "windows\installer\apk_doc_setup.iss"
```
