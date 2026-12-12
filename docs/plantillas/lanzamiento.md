# Lista de lanzamiento: __TITULO__

## 1. Antes de subir el contenido

- [ ] `ADMIN_EMAIL` real en *Ajustes → Generales*: ahí llegan los mensajes del formulario
- [ ] Contraseñas largas y un usuario por persona: `bin/push-content` copia los usuarios locales
- [ ] Nada de `admin` ni de usuarios de prueba
- [ ] Todo en un commit de `main`: `bin/deploy` solo sube eso

## 2. Revisión con el cliente (`WP_ENV='staging'`, oculta a los buscadores)

- [ ] Todas las páginas cargan con HTTPS, en ordenador y en móvil (menú incluido)
- [ ] Las fotos de fondo se ven, no solo las normales
- [ ] `/.env` y `/xmlrpc.php` responden 403
- [ ] El código de la página lleva `noindex`
- [ ] El cron funciona: `wp cron event list` no tiene tareas atrasadas. Sin él no se actualizan las estadísticas ni cambia su clave diaria
- [ ] Correo: FluentSMTP configurado, mensaje de prueba del formulario recibido y «¿Has olvidado tu contraseña?» probado
- [ ] Tras un acceso fallido a propósito, *Limit Login Attempts* muestra tu IP y no la de un proxy. Si no, unos pocos fallos bloquearían a todo el mundo
- [ ] Verificación en dos pasos en cada administrador
- [ ] El cliente entra como **Editor**: cambia páginas e imágenes, pero no ajustes ni usuarios
- [ ] Una visita en ventana privada aparece en las estadísticas
- [ ] Guía del panel probada paso a paso, y correo enviado

## 3. Publicar (con los datos del cliente)

- [ ] No queda ningún hueco entre corchetes
- [ ] Aviso legal y política de privacidad revisados por su asesoría, publicados y enlazados en el pie
- [ ] La política describe lo que hace la web: si hay mapas, vídeos, píxeles o tienda, hay que añadirlos
- [ ] Fotos con licencia, sin marcas de otras empresas
- [ ] Copia de la base de datos
- [ ] Si cambia el dominio: DNS, certificado, `WP_HOME` en `shared/.env` y `wp search-replace` con las dos formas de la URL (`https://…` y `https:\/\/…`)
- [ ] `WP_ENV='production'`: ya no aparece `noindex`, y `/robots.txt` enlaza el sitemap
- [ ] Sitemap enviado en Google Search Console
- [ ] Copias de seguridad funcionando y una restauración probada
- [ ] **No volver a usar `bin/push-content`**: borraría los cambios del cliente y las estadísticas
