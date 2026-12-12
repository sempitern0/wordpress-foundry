<?php

/**
 * Páginas de Elementor por código: el primer montaje de una web, repetible y
 * versionado, que el cliente puede seguir editando después en el editor.
 *
 *   // bin/lib/paginas.php
 *   require dirname(__DIR__, 2) . '/modules/elementor/builder.php';
 *   foundry_el_save('Inicio', [
 *       foundry_el_section([
 *           foundry_el_heading('Título', 'h1'),
 *           foundry_el_text('<p>Entradilla</p>'),
 *           foundry_el_button('Contacto', '/contacto/'),
 *       ]),
 *   ]);
 *
 *   ddev wp eval-file bin/lib/paginas.php
 *
 * Los colores son los globales del editor (primary, secondary, text, accent): si
 * cambia la paleta, cambian las páginas.
 */

if (! defined('ELEMENTOR_VERSION')) {
    throw new RuntimeException('Elementor no está activo');
}

/** Margen o relleno en píxeles, como en CSS: arriba, derecha, abajo, izquierda. */
function foundry_el_px(int $top, ?int $right = null, ?int $bottom = null, ?int $left = null): array
{
    return [
        'unit' => 'px', 'top' => (string) $top, 'right' => (string) ($right ?? $top), 'bottom' => (string) ($bottom ?? $top),
        'left' => (string) ($left ?? $right ?? $top), 'isLinked' => false,
    ];
}

/** Colores globales: ['text_color' => 'primary']. */
function foundry_el_colors(array $map): array
{
    return ['__globals__' => array_map(static fn(string $id): string => "globals/colors?id={$id}", $map)];
}

/** Contenedor. $inner = dentro de otro. La clase CSS va en 'css_classes'. */
function foundry_el_box(array $settings, array $children, bool $inner = false): array
{
    return ['id' => foundry_el_id(), 'elType' => 'container', 'isInner' => $inner, 'settings' => $settings, 'elements' => $children];
}

/** Cualquier widget. La clase CSS va en '_css_classes'. */
function foundry_el_widget(string $type, array $settings): array
{
    return ['id' => foundry_el_id(), 'elType' => 'widget', 'widgetType' => $type, 'settings' => $settings, 'elements' => []];
}

function foundry_el_id(): string
{
    return bin2hex(random_bytes(4));
}

function foundry_el_heading(string $text, string $tag = 'h2', string $color = 'primary', string $class = ''): array
{
    return foundry_el_widget('heading', ['title' => $text, 'header_size' => $tag, '_css_classes' => $class] + foundry_el_colors(['title_color' => $color]));
}

function foundry_el_text(string $html, string $color = 'text', string $class = ''): array
{
    return foundry_el_widget('text-editor', ['editor' => $html, '_css_classes' => $class] + foundry_el_colors(['text_color' => $color]));
}

function foundry_el_button(string $text, string $url, string $class = ''): array
{
    return foundry_el_widget('button', [
        'text' => $text, 'link' => ['url' => $url, 'is_external' => '', 'nofollow' => ''], 'background_background' => 'classic', '_css_classes' => $class,
    ] + foundry_el_colors(['background_color' => 'accent']));
}

/** Imagen de la biblioteca de medios. */
function foundry_el_image(int $attachment, string $class = ''): array
{
    return foundry_el_widget('image', [
        'image' => ['id' => $attachment, 'url' => (string) wp_get_attachment_url($attachment)], 'image_size' => 'large', '_css_classes' => $class,
    ]);
}

/** Sección de ancho completo con el contenido centrado. */
function foundry_el_section(array $children, array $extra = []): array
{
    return foundry_el_box($extra + [
        'content_width' => 'boxed', 'flex_direction' => 'column', 'padding' => foundry_el_px(96, 24), 'padding_mobile' => foundry_el_px(56, 20),
        'flex_gap' => ['unit' => 'px', 'column' => '24', 'row' => '24', 'isLinked' => true],
    ], $children);
}

/** Columnas iguales; una sola en tableta y móvil. */
function foundry_el_grid(array $children, int $columns = 3): array
{
    return foundry_el_box([
        'container_type' => 'grid', 'content_width' => 'full', 'padding' => foundry_el_px(0),
        'grid_columns_grid' => ['unit' => 'fr', 'size' => $columns],
        'grid_columns_grid_tablet' => ['unit' => 'fr', 'size' => 1], 'grid_columns_grid_mobile' => ['unit' => 'fr', 'size' => 1],
        'grid_rows_grid' => ['unit' => 'fr', 'size' => 1],
        'grid_gaps' => ['unit' => 'px', 'column' => '32', 'row' => '32', 'isLinked' => true],
    ], $children, true);
}

/**
 * Crea o actualiza la página. Si alguien la ha editado desde la última vez no la
 * toca, salvo con FOUNDRY_FORCE=1 (ddev exec FOUNDRY_FORCE=1 wp eval-file …).
 */
function foundry_el_save(string $title, array $data): int
{
    $found = get_posts(['post_type' => 'page', 'title' => $title, 'post_status' => ['publish', 'draft', 'private'], 'numberposts' => 1, 'fields' => 'ids']);
    $id = $found[0] ?? wp_insert_post(['post_type' => 'page', 'post_status' => 'publish', 'post_title' => $title]);
    $hash = (string) get_post_meta($id, '_foundry_el_hash', true);
    $current = (string) get_post_meta($id, '_elementor_data', true);
    if ($current !== '' && md5($current) !== $hash && ! getenv('FOUNDRY_FORCE')) {
        WP_CLI::warning("{$title}: editada a mano, no se toca (FOUNDRY_FORCE=1 para rehacerla)");

        return $id;
    }
    update_post_meta($id, '_elementor_data', wp_slash(wp_json_encode($data)));
    update_post_meta($id, '_elementor_edit_mode', 'builder');
    update_post_meta($id, '_elementor_template_type', 'wp-page');
    update_post_meta($id, '_elementor_version', ELEMENTOR_VERSION);
    update_post_meta($id, '_wp_page_template', 'elementor_header_footer');
    update_post_meta($id, '_foundry_el_hash', md5((string) get_post_meta($id, '_elementor_data', true)));
    Elementor\Plugin::$instance->files_manager->clear_cache();
    WP_CLI::log("  {$title}: " . get_permalink($id));

    return $id;
}
