<?php

/**
 * Área privada con Members (la ejecuta provision.sh con `wp eval-file -`).
 *
 * Recibe key=valor en $args: roles (separados por comas), locale.
 * La primera vez crea los niveles y la página; después no los toca.
 */
if (! defined('WP_CLI') || ! function_exists('members_set_post_roles')) {
    fwrite(STDERR, "Requiere WP-CLI con Members activo\n");
    exit(1);
}

/** @var array<int, string> $args */
$cfg = [];
foreach ($args as $arg) {
    [$key, $value] = array_pad(explode('=', $arg, 2), 2, '');
    $cfg[$key] = trim($value);
}

$roles = []; // slug => nombre
foreach (explode(',', $cfg['roles'] ?? '') as $name) {
    $name = trim($name);
    $slug = str_replace('-', '_', sanitize_title($name));
    if ($slug === '' || mb_strlen($name) > 40) {
        WP_CLI::error("MEMBERS_ROLES: nombre de nivel vacío o no válido: '{$name}' (p. ej. Socio, Junta directiva)");
    }
    if (isset($roles[$slug])) {
        WP_CLI::error("MEMBERS_ROLES repite el nivel '{$name}'");
    }
    // Un nivel solo lee. Reutilizar editor, administrator… daría por socio a quien gestiona la web.
    if (array_diff(array_keys(array_filter(get_role($slug)->capabilities ?? [])), ['read', 'level_0']) !== []) {
        WP_CLI::error("MEMBERS_ROLES: '{$name}' ya es un rol con permisos de gestión; usa otro nombre");
    }
    $roles[$slug] = $name;
}

// Con la marca puesta manda el panel: renombrar o borrar la página o un nivel no los recrea.
if (get_option('foundry_members_provisioned') === '1') {
    WP_CLI::success('Área privada: sin cambios');

    return;
}
$changes = 0;
$spanish = str_starts_with($cfg['locale'] ?? '', 'es');

// --- 1. Niveles de acceso ---------------------------------------------------------
foreach ($roles as $slug => $name) {
    if (get_role($slug) === null) {
        add_role($slug, $name, ['read' => true]);
        WP_CLI::log("  nivel «{$name}»");
        $changes++;
    }
}

// --- 2. Ajustes del plugin: aviso en el idioma del sitio y sin petición de reseña ---
update_option('members_settings', array_merge(members_get_default_settings(), (array) get_option('members_settings', []), [
    'content_permissions_error' => $spanish ? 'Este contenido es solo para socios.' : 'This content is for members only.',
    'review_prompt_removed' => true,
]));

// --- 3. Página del área privada ---------------------------------------------------
$slug = $spanish ? 'area-privada' : 'members-area';
$page = get_page_by_path($slug);
if (! $page) {
    $text = $spanish
        ? 'Este espacio es solo para socios. Sus páginas hijas también quedan protegidas.'
        : 'This space is for members only. Its child pages are protected too.';
    // Nace como borrador: no se publica hasta que tiene los permisos puestos.
    $id = wp_insert_post([
        'post_type' => 'page',
        'post_status' => 'draft',
        'post_title' => $spanish ? 'Área privada' : 'Members area',
        'post_name' => $slug,
        'post_content' => "<!-- wp:paragraph -->\n<p>{$text}</p>\n<!-- /wp:paragraph -->\n\n<!-- wp:loginout /-->",
    ], true);
    if (is_wp_error($id)) {
        WP_CLI::error('Página del área privada: ' . $id->get_error_message());
    }
    members_set_post_roles($id, array_keys($roles));
    wp_publish_post($id);
    update_option('foundry_members_page', $id, false);
    WP_CLI::log("  página /{$slug}/");
    $changes++;
} elseif (! members_has_post_roles($page->ID)) {
    WP_CLI::warning("Ya existe /{$slug}/ y es pública: elige quién la ve en el editor (Members → Permisos de contenido)");
} else {
    update_option('foundry_members_page', $page->ID, false);
}

update_option('foundry_members_provisioned', '1', false);
WP_CLI::success("Área privada: {$changes} cambios");
