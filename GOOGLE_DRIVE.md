# Subida de PDF a Google Drive

`upload-to-drive.robot` ejecuta `vendor/google-drive/upload_to_drive.py`. Los flujos de préstamo de Windows y Linux llaman al robot al final, después de la devolución. El robot revisa `results/decrypted`, incluidos los PDF de ejecuciones anteriores que sigan allí. Sube únicamente archivos con extensión PDF y compara el SHA-256 con los archivos de la carpeta de destino para omitir contenido idéntico aunque cambie el nombre.

## 1. Preparar la carpeta y el cliente OAuth

1. Abre la carpeta en [Google Drive](https://drive.google.com/drive/my-drive) con una cuenta que pueda escribir en ella. Si accedes desde una unidad montada de Windows, abre la misma carpeta en Drive web. En una URL como `https://drive.google.com/drive/folders/ID_DE_LA_CARPETA?usp=sharing`, copia el texto entre `/folders/` y `?`.
2. Selecciona en Google Cloud el proyecto donde vas a configurar OAuth y habilita la [Google Drive API](https://console.cloud.google.com/apis/library/drive.googleapis.com).
3. En [Google Auth Platform → Clientes](https://console.cloud.google.com/auth/clients), crea un cliente OAuth de tipo **Aplicación de escritorio** y descarga el JSON `client_secret_*.json`. Guárdalo localmente fuera de los commits.
4. Si el proyecto es **Externo** y está **En pruebas**, abre [Público o Audiencia](https://console.cloud.google.com/auth/audience) y añade como **usuario de prueba** el correo exacto de la cuenta que autorizará Drive.

## 2. Ejecutar en local

En el bloque `*** Variables ***` de `credentials.resource`, añade el ID de tu carpeta y la ruta al JSON del cliente. Usa barras `/` en la ruta para que Robot Framework no interprete las barras invertidas como escapes. Este ejemplo supone que el JSON está en la raíz del repositorio.

```robotframework
${GOOGLE_DRIVE_FOLDER_ID}    ID_DE_LA_CARPETA
${GOOGLE_APPLICATION_CREDENTIALS}    ${CURDIR}/client_secret_NOMBRE_REAL.json
```

En PowerShell, desde la raíz del repositorio y con el entorno virtual ya creado:

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\robot.exe upload-to-drive.robot
```

Cuando haya PDF disponibles, el primer arranque con el cliente de escritorio abrirá el navegador. Autoriza Drive con la cuenta del paso anterior. El robot guarda las credenciales autorizadas en `%APPDATA%\autobiblio\drive-*.json` en Windows o en `~/.config/autobiblio/` si no existe `APPDATA`. Reutiliza esas credenciales en las siguientes ejecuciones. Este flujo funciona sin `gcloud`.

El robot lee primero `credentials.resource` y usa las variables de entorno como alternativa para los valores que falten. Si ya tienes un JSON de Application Default Credentials autorizado para Drive, también puedes indicar su ruta en `GOOGLE_APPLICATION_CREDENTIALS`. El JSON del cliente de escritorio y el JSON de credenciales autorizadas cumplen funciones distintas.

Si prefieres generar esas credenciales con `gcloud`, usa el JSON del cliente descargado como entrada y solicita ambos permisos:

```cmd
gcloud auth application-default login --client-id-file="C:\ruta\client_secret_NOMBRE_REAL.json" --scopes="https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/drive"
```

En Windows, el archivo de salida habitual es `%APPDATA%\gcloud\application_default_credentials.json`. Usa su ruta en `GOOGLE_APPLICATION_CREDENTIALS`, con barras `/` si la escribes en Robot. [Configuración de credenciales predeterminadas en local](https://docs.cloud.google.com/docs/authentication/set-up-adc-local-dev-environment)

## 3. Ejecutar en GitHub Actions

En **Settings → Secrets and variables → Actions** del repositorio, añade estos valores:

| Pestaña | Nombre | Valor |
|---|---|---|
| Variables | `GOOGLE_DRIVE_FOLDER_ID` | ID de la carpeta de Drive |
| Secrets | `GOOGLE_DRIVE_CREDENTIALS_JSON` | Contenido completo del `drive-*.json` generado tras autorizar el robot en local |

Los workflows de préstamo de Windows y Linux leen esos valores. Actions utiliza el token de renovación del JSON autorizado y ejecuta la subida sin navegador. Guarda ese JSON únicamente como secreto de Actions o en la caché local. El JSON `client_secret_*.json` sirve para iniciar el consentimiento en local.

Si falta el ID de carpeta, se omite la subida. Google aplica una caducidad de **siete días** al token de renovación de una app externa en pruebas que solicita acceso a Drive. Para seguir en pruebas, vuelve a autorizar en local cuando caduque y actualiza el secreto. [Caducidad de tokens OAuth](https://developers.google.com/identity/protocols/oauth2#expiration)

## 4. Publicar una app externa

1. En [Información de marca](https://console.cloud.google.com/auth/branding), guarda el nombre de la app, el correo de asistencia y el contacto del desarrollador. El correo de asistencia se selecciona en su propio desplegable.
2. En [Público o Audiencia](https://console.cloud.google.com/auth/audience), pulsa **Publicar app**. Si aparece deshabilitado y Google te remite a Marca, completa los campos de dominio con páginas públicas reales. El logotipo es opcional.
3. Cuando la app figure **En producción** y puedas autorizarla, mueve temporalmente el `drive-*.json` de ese cliente fuera de la caché y ejecuta el robot en local con algún PDF. Autoriza de nuevo y reemplaza `GOOGLE_DRIVE_CREDENTIALS_JSON` en GitHub con el archivo recién generado. Así el workflow utilizará el token emitido en producción.

Publicar y verificar la marca son pasos distintos. El robot solicita el alcance restringido `https://www.googleapis.com/auth/drive`. Si Google te pide verificar la marca, sigue el paso siguiente. Para una automatización de una sola cuenta existe también el [modo Personal](https://console.cloud.google.com/auth/overview/personal), que se elige al crear un proyecto y no tiene la caducidad de siete días del modo Pruebas. Un proyecto externo existente no se puede convertir a ese modo. [Información de marca](https://support.google.com/cloud/answer/15549049?hl=es) · [Modo Personal](https://support.google.com/cloud/answer/15544987?hl=es)

## 5. GitHub Pages y verificación de marca

En `mrg321/autobiblio`, GitHub Pages ya publica desde `main:/docs`. En otro repositorio puedes configurar el mismo origen en **Settings → Pages → Deploy from a branch**, seleccionando `main` y `/docs`, después de añadir las páginas a esa carpeta.

| Campo en Información de marca | Valor para Autobiblio |
|---|---|
| Página principal | [https://mrg321.github.io/autobiblio/](https://mrg321.github.io/autobiblio/) |
| Política de privacidad | [https://mrg321.github.io/autobiblio/privacidad.html](https://mrg321.github.io/autobiblio/privacidad.html) |
| Condiciones del servicio | [https://mrg321.github.io/autobiblio/condiciones.html](https://mrg321.github.io/autobiblio/condiciones.html) |
| Dominio autorizado | `mrg321.github.io` |

Si Google indica que la página principal no está registrada a tu nombre:

1. Abre [Search Console](https://search.google.com/search-console/) con una cuenta que sea propietaria o editora del proyecto OAuth. Añade una propiedad de tipo **Prefijo de URL** con `https://mrg321.github.io/autobiblio/`.
2. En **Archivo HTML**, descarga el fichero `google….html` de Google. Publícalo en `docs/` de la rama `main` conservando su nombre y contenido. Espera al despliegue de Pages y comprueba que la URL exacta mostrada por Search Console devuelve el archivo públicamente, sin iniciar sesión ni pasar por una redirección.
3. Pulsa **Verificar** en Search Console. Si el archivo no aparece, comprueba el nombre y que la URL incluya `/autobiblio/`. Cuando Search Console confirme la propiedad, espera las **24 horas** que indica el aviso antes de reintentar en el **Centro de verificación** de Google Auth Platform. Deja publicado el archivo.
4. Si Google sigue rechazando la marca tras ese plazo, comprueba si exige acreditar el dominio autorizado completo. La propiedad con prefijo `/autobiblio/` cubre esa ruta. Para acreditar `https://mrg321.github.io/` con el método HTML, el archivo debe publicarse en la raíz de ese sitio, siguiendo la URL que muestre Search Console. También puedes usar un dominio propio verificado y actualizar las URLs de marca.

[Verificar la propiedad en Search Console](https://support.google.com/webmasters/answer/9008080?hl=es) · [Requisitos de verificación de marca](https://developers.google.com/identity/verification/authentication-verification)

## Errores habituales

| Error | Qué revisar |
|---|---|
| `No module named 'google.auth'` | Instala `requirements.txt` con el Python del entorno virtual que usa Robot Framework. |
| `File C:gitrepos… was not found` | Corrige la ruta en `credentials.resource` para usar barras `/` y confirma que el archivo existe. |
| `403 access_denied` durante el consentimiento | En modo Pruebas, añade como usuario de prueba el correo con el que seleccionaste la cuenta de Google. |
| **Necesitas acceso adicional al proyecto** | Selecciona el proyecto por su ID real con la cuenta que lo administra. Si sigue bloqueado, pide al administrador que configure el cliente OAuth o revise tus permisos. |
| `403 insufficient authentication scopes` al consultar la carpeta | Vuelve a autorizar con el cliente OAuth del proyecto y concede acceso a Drive. Un token de Cloud SDK con solo `cloud-platform` no concede ese acceso. |
| `invalid_grant` en Actions | Comprueba si el token se emitió en modo Pruebas, caducó o fue revocado. Autoriza en local de nuevo y sustituye el secreto. |
