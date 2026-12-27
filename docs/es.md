# PenguinOps · Primeros pasos

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

Después de [instalar](../install/README.md) el DEB o RPM, ejecute `penguinops --lang es` desde cualquier directorio, incluso por SSH. Use su cuenta habitual. Para los ejemplos siguientes, abra `/usr/share/penguinops`, la carpeta portátil o la raíz del proyecto. Conserve la estructura de carpetas.

```bash
export PO_LANG=es
bash checks/selfcheck.sh
./penguinops
```

Seleccione una acción marcada como `[No disponible]` para ver qué herramientas faltan. En el menú interactivo puede confirmar la instalación y reanudar la acción tras una nueva comprobación. Pulsar Enter rechaza la instalación, incluso con `--no-confirms`. Los comandos directos y los menús redirigidos solo indican cómo instalar las dependencias que faltan.

El menú se ha renumerado. Use `1` para diagnóstico del servidor, `2` para seguridad y acceso, `3` para copias y retención, `4` para contenedores, `5` para certificados y claves y `6` para el entorno de shell. Revise las secuencias de teclas guardadas. Tanto `5 → 7` como `2 → 7` abren el mismo generador de claves SSH.

Use `↑` y `↓` para recorrer las opciones y los atajos al pie del menú. `Enter` selecciona la opción resaltada. También puede escribir un número o un atajo y pulsar `Enter`. Al volver se conservan la página y la selección.

Tras leer el resultado, pulse `Enter` para volver al menú. Si ejecuta varios comandos, solo hay una pausa al final. Los comandos directos y las sesiones con entrada o salida redirigida omiten la pausa. Las consultas de registros resaltan errores y advertencias. Use `NO_COLOR=1` para desactivar los colores.

Use `R` para el resumen del sistema, `S` para la revisión guiada de seguridad, `V` para verificar la instalación, `/` para buscar, `I` para cambiar el idioma y `?` para la ayuda. Use `0` para volver y `/0` para cancelar un formulario. Cuando aparezcan, `A` lleva a la página anterior y `S` a la siguiente. Al buscar `Certbot`, cada acción aparece una sola vez.

En diagnóstico, `C` muestra el catálogo completo. En un grupo, escriba `1,3` para revisar dos comandos o `F 1` para añadir un favorito. `T` o `Todos` selecciona toda la lista filtrada.

Estos ejemplos muestran métricas locales, enumeran diagnósticos de lectura y simulan una actualización de Docker sin descargar imágenes. Añada `--run` al módulo del servidor para ejecutar las comprobaciones de lectura.

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

Crear copias de seguridad, claves y certificados no requiere confirmación adicional. Las tareas habituales usan preguntas de sí/no con “no” por defecto. Borrar copias, depurar el journal o cambiar permisos de acceso exige `CONFIRM`. Con `./penguinops --no-confirms` se omite esa palabra durante la sesión y se mantienen las preguntas de sí/no. Responda con `sí` o `no`, o solo con `s` o `n`.

Antes de modificar SSH o el firewall, mantenga la sesión abierta, inicie otra y pruebe `sudo -v`. Después, compruebe el acceso de nuevo. Para conservar los cambios, escriba `CONFIRM` o responda sí con `--no-confirms` en un plazo de cinco minutos. De lo contrario, la herramienta intentará revertir los cambios. Para la recuperación manual, consulte `RESTORE.txt`.

La rutina de copias conserva los archivos existentes. `--dry-run-clean` crea las copias elegidas y simula la limpieza. `--clean` solicita el borrado. Recuperar un contenedor no deshace las escrituras en los volúmenes.

[Guías detalladas](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
