<?php

/**
 * Plugin Name:  Foundry Members
 * Description:  Área privada sin fugas: acceso con login, socios fuera del panel y contenido fuera de buscador y sitemap.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 *
 * Lo instala el módulo members (modules/members). Members decide quién ve cada
 * página; aquí se cierra lo que deja a la vista (p. ej. la meta descripción).
 */

if (! defined('ABSPATH')) {
    exit;
}

/*
 * Páginas protegidas: no se llega a generar el HTML. Members solo sustituye el
 * contenido, y el plugin de SEO lo seguiría poniendo en la meta descripción.
 */
add_action('template_redirect', static function (): void {
    if (! function_exists('members_can_current_user_view_post') || ! is_singular()) {
        return;
    }
    $id = get_queried_object_id();
    if (members_can_current_user_view_post($id)) {
        return;
    }

    nocache_headers();
    if (! is_user_logged_in()) {
        wp_safe_redirect(wp_login_url((string) get_permalink($id)));
        exit;
    }
    wp_die(esc_html(members_get_setting('content_permissions_error')), '', ['response' => 403, 'back_link' => true]);
}, 0);

// Buscador, archivos y feeds: sin las entradas que esa persona no puede abrir.
// Si salieran, buscar una frase bastaría para saber si está en un documento privado.
add_action('pre_get_posts', static function (WP_Query $query): void {
    if (is_admin() || ! $query->is_main_query() || $query->is_singular() || ! function_exists('members_get_hidden_protected_post_ids')) {
        return;
    }
    $hidden = members_get_hidden_protected_post_ids();
    if ($hidden !== []) {
        $query->set('post__not_in', array_merge((array) $query->get('post__not_in'), $hidden));
    }
});

// Sitemaps (el de WordPress y el de The SEO Framework): siempre lo que ve un
// visitante, aunque lo genere un administrador, porque se guarda en caché.
$foundry_members_sitemap = static function (array $args): array {
    if (! function_exists('members_get_hidden_protected_post_ids')) {
        return $args;
    }
    $user = get_current_user_id();
    wp_set_current_user(0);
    $args['post__not_in'] = array_merge((array) ($args['post__not_in'] ?? []), members_get_hidden_protected_post_ids());
    wp_set_current_user($user);

    return $args;
};
add_filter('wp_sitemaps_posts_query_args', $foundry_members_sitemap);
add_filter('the_seo_framework_sitemap_hpt_query_args', $foundry_members_sitemap);
add_filter('the_seo_framework_sitemap_nhpt_query_args', $foundry_members_sitemap);

// Al cambiar quién ve una página, el sitemap guardado deja de valer.
$foundry_members_refresh = static function ($meta_id, $post_id, $key): void {
    if ($key === '_members_access_role' && function_exists('tsf')) {
        tsf()->sitemap()->cache()->clear_sitemap_caches();
    }
};
add_action('added_post_meta', $foundry_members_refresh, 10, 3);
add_action('updated_post_meta', $foundry_members_refresh, 10, 3);
add_action('deleted_post_meta', $foundry_members_refresh, 10, 3);

/*
 * Socios fuera del panel: quien solo puede leer no ve la barra ni el escritorio.
 * Conserva su perfil, donde cambia la contraseña y activa la verificación en dos pasos.
 */
function foundry_members_only_reads(WP_User $user): bool
{
    $caps = array_keys(array_filter($user->allcaps));

    return $user->exists() && array_diff($caps, $user->roles, ['read', 'level_0', 'exist']) === [];
}

function foundry_members_home(WP_User $user): string
{
    $page = (int) get_option('foundry_members_page');
    $visible = $page && get_post_status($page) === 'publish'
        && function_exists('members_can_user_view_post') && members_can_user_view_post($user->ID, $page);

    return $visible ? (string) get_permalink($page) : home_url('/');
}

add_filter('show_admin_bar', static fn(bool $show): bool => $show && ! foundry_members_only_reads(wp_get_current_user()));

add_action('admin_init', static function (): void {
    $allowed = wp_doing_ajax() || in_array($GLOBALS['pagenow'] ?? '', ['admin-post.php', 'profile.php'], true);
    if (! $allowed && foundry_members_only_reads(wp_get_current_user())) {
        wp_safe_redirect(foundry_members_home(wp_get_current_user()));
        exit;
    }
});

// Con la tienda, WooCommerce también cerraría el perfil a los socios. Los clientes
// de la tienda siguen usando «Mi cuenta».
add_filter('woocommerce_prevent_admin_access', static function (bool $prevent): bool {
    $user = wp_get_current_user();
    $member = foundry_members_only_reads($user) && ! in_array('customer', $user->roles, true);

    return $prevent && ! ($member && ($GLOBALS['pagenow'] ?? '') === 'profile.php');
});

// Al entrar sin venir de ninguna página, directo al área privada.
add_filter('login_redirect', static function ($to, $requested, $user) {
    $asked = $requested !== '' && ! str_starts_with((string) $requested, admin_url());
    if ($asked || ! $user instanceof WP_User || ! foundry_members_only_reads($user)) {
        return $to;
    }
    // Ya ha entrado, pero WordPress no lo da por identificado hasta la siguiente
    // petición y Members no le dejaría ver la página.
    wp_set_current_user($user->ID);

    return foundry_members_home($user);
}, 10, 3);

/*
 * Members sin ruido: ni descarga anuncios de su empresa ni muestra sus pantallas
 * promocionales (con DISALLOW_FILE_MODS tampoco se podría instalar nada).
 */
add_filter('pre_schedule_event', static function ($pre, $event) {
    return ($event->hook ?? '') === 'members_admin_notifications_update' ? false : $pre;
}, 10, 2);
add_filter('members_admin_notifications_has_access', '__return_false');
add_action('admin_menu', static function (): void {
    foreach (['members-growth-tools', 'members-payments', 'members-about'] as $page) {
        remove_submenu_page('members', $page);
    }
}, PHP_INT_MAX);
