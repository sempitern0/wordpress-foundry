<?php

/**
 * Plugin Name:  Foundry Hardening
 * Description:  Endurecimiento base: XML-RPC, enumeración de usuarios, versión, login, contraseñas y cabeceras.
 * Version:      1.1.0
 * Author:       sempitern0
 * License:      MIT
 */

if (! defined('ABSPATH')) {
    exit;
}

/*
 * XML-RPC y pingbacks
 * xmlrpc.php responde 403. Reactivar (p. ej. para Jetpack) exige DOS cambios:
 *   1. add_filter('foundry_xmlrpc', '__return_true');  (desde otro mu-plugin)
 *   2. En producción, quitar los `location ... xmlrpc.php { deny all; }` del vhost
 *      de nginx (deploy/server/nginx-site.conf), que cortan la petición antes de PHP.
 */
add_action('muplugins_loaded', static function (): void {
    if (defined('XMLRPC_REQUEST') && XMLRPC_REQUEST && ! apply_filters('foundry_xmlrpc', false)) {
        status_header(403);
        header('Content-Type: text/plain; charset=utf-8');
        exit('XML-RPC is disabled.');
    }
}, PHP_INT_MAX);
add_filter('xmlrpc_enabled', '__return_false');
add_filter('pings_open', '__return_false', PHP_INT_MAX);
add_filter('xmlrpc_methods', static function (array $methods): array {
    unset($methods['pingback.ping'], $methods['pingback.extensions.getPingbacks']);

    return $methods;
});
add_filter('wp_headers', static function (array $headers): array {
    unset($headers['X-Pingback']);

    return $headers;
});
add_filter('bloginfo_url', static function (string $output, string $show): string {
    return $show === 'pingback_url' ? '' : $output;
}, 10, 2);

/*
 * Enumeración de usuarios
 */
const FOUNDRY_USERS_ROUTE = '#^/wp/v2/users(/|$)#';

// REST: los endpoints de usuarios exigen sesión.
// - rest_endpoints: los quita también para peticiones internas (rest_do_request).
// - rest_authentication_errors: devuelve 401 (y no 404) en peticiones HTTP.
add_filter('rest_endpoints', static function (array $endpoints): array {
    if (is_user_logged_in()) {
        return $endpoints;
    }

    foreach (array_keys($endpoints) as $route) {
        if (preg_match(FOUNDRY_USERS_ROUTE, $route)) {
            unset($endpoints[$route]);
        }
    }

    return $endpoints;
});

add_filter('rest_authentication_errors', static function ($result) {
    if ($result !== null || is_user_logged_in()) {
        return $result;
    }

    $route = $GLOBALS['wp']->query_vars['rest_route'] ?? '';
    if (preg_match(FOUNDRY_USERS_ROUTE, (string) $route)) {
        return new WP_Error('rest_forbidden', __('Sorry, you are not allowed to do that.'), ['status' => 401]);
    }

    return $result;
});

// ?author=N no debe redirigir a /author/<usuario>/, y los archivos de autor
// (que exponen el nombre de usuario) se desactivan para visitantes.
// Reactivar archivos de autor con: add_filter('foundry_author_archives', '__return_true');
add_action('template_redirect', static function (): void {
    if (is_user_logged_in()) {
        return;
    }

    $by_id = isset($_GET['author']);
    $archive = is_author() && ! apply_filters('foundry_author_archives', false);

    if ($by_id || $archive) {
        wp_safe_redirect(home_url('/'), 301);
        exit;
    }
}, 0);

add_filter('redirect_canonical', static function ($redirect, $requested) {
    if (! is_user_logged_in() && preg_match('/[?&]author=/i', (string) $requested)) {
        return false;
    }

    return $redirect;
}, 10, 2);

// Los sitemaps no publican usuarios.
add_filter('wp_sitemaps_add_provider', static function ($provider, string $name) {
    return $name === 'users' ? false : $provider;
}, 10, 2);

/*
 * Versión de WordPress
 */
remove_action('wp_head', 'wp_generator');
add_filter('the_generator', '__return_empty_string');

/*
 * Login
 */
add_filter('login_errors', static fn(): string => __('Incorrect username or password.'));

/*
 * Contraseñas: longitud mínima fuera de local, y nunca con el nombre de usuario
 * dentro. Cambiar la longitud: add_filter('foundry_password_min_length', fn() => 16);
 */
function foundry_password_error(string $password, string $login = ''): string
{
    $min = (int) apply_filters('foundry_password_min_length', 12);
    if (mb_strlen($password) < $min) {
        return sprintf('La contraseña debe tener al menos %d caracteres.', $min);
    }
    if ($login !== '' && stripos($password, $login) !== false) {
        return 'La contraseña no puede contener el nombre de usuario.';
    }

    return '';
}

if (! in_array(wp_get_environment_type(), ['local', 'development'], true)) {
    $foundry_check_password = static function (WP_Error $errors, mixed $user): void {
        $password = (string) wp_unslash($_POST['pass1'] ?? '');
        $message = $password === '' ? '' : foundry_password_error($password, (string) ($user->user_login ?? ''));
        if ($message !== '') {
            $errors->add('foundry_password', $message);
        }
    };
    add_action('user_profile_update_errors', static fn(WP_Error $errors, bool $update, $user) => $foundry_check_password($errors, $user), 10, 3);
    add_action('validate_password_reset', $foundry_check_password, 10, 2);
}

/*
 * Contraseñas de aplicación (reactivar con: add_filter('foundry_application_passwords', '__return_true');)
 */
add_filter('wp_is_application_passwords_available', static fn(): bool => (bool) apply_filters('foundry_application_passwords', false));

/*
 * Cabeceras de seguridad básicas (HSTS y CSP van en el servidor web).
 * En producción las envía nginx en todas las respuestas, también las estáticas,
 * y oculta estas con fastcgi_hide_header para que no se dupliquen. Aquí cubren
 * DDEV, CI y servidores sin la plantilla. Si cambias una política, cámbiala
 * también en deploy/server/nginx-site.conf.
 */
add_action('send_headers', 'foundry_security_headers');
add_action('login_init', 'foundry_security_headers');
add_action('admin_init', 'foundry_security_headers');

function foundry_security_headers(): void
{
    if (headers_sent()) {
        return;
    }

    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: SAMEORIGIN');
    header('Referrer-Policy: strict-origin-when-cross-origin');
    header('Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=()');
}
