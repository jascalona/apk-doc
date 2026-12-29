# Compilado de ApkDoc para Windows (x64)

Esta carpeta almacena el paquete compilado portable para **Windows 10 / 11 (64 bits)**:

- **`ApkDoc_Windows_x64.zip`**: Se genera automáticamente mediante GitHub Actions (`.github/workflows/build_windows.yml`) cada vez que se hace `push` a la rama `windows` (o al ejecutar manualmente el workflow desde la pestaña **Actions** en GitHub).

## Cómo ejecutarlo en Windows
1. Descarga `ApkDoc_Windows_x64.zip` (desde esta carpeta en la rama `windows` o desde **Actions → Artifacts** en GitHub).
2. Descomprime la carpeta completa en tu PC (ej. `C:\ApkDoc\`).
3. Ejecuta **`ApkDoc.exe`** *(mantén las librerías `.dll` y la carpeta `data\` junto al ejecutable)*.

## Compilación manual en una PC con Windows
Si prefieres compilarlo localmente en Windows (requiere Visual Studio 2022 con carga *Desktop development with C++* y Modo de desarrollador activo):

```powershell
flutter pub get
flutter build windows --release
Compress-Archive -Path "build\windows\x64\runner\Release\*" -DestinationPath "dist\windows\ApkDoc_Windows_x64.zip" -Force
```
