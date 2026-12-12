<?php

/**
 * Ajustes iniciales de Elementor (lo ejecuta provision.sh con `wp eval-file -`).
 * Recibe clave=valor en $args: color, accent. Los colores solo se ponen una vez:
 * después mandan los ajustes globales del editor.
 */

if (! defined('WP_CLI') || ! class_exists(Elementor\Plugin::class)) {
    fwrite(STDERR, "Requiere WP-CLI con Elementor activo\n");
    exit(1);
}

/** @var array<int, string> $args */
$cfg = [];
foreach ($args as $arg) {
    [$key, $value] = array_pad(explode('=', $arg, 2), 2, '');
    $cfg[$key] = trim($value);
}

if (get_option('foundry_elementor_ready')) {
    WP_CLI::success('Elementor ya configurado: sin cambios');

    return;
}

$kit = Elementor\Plugin::$instance->kits_manager->get_active_id();
if (! $kit || ! get_post($kit)) {
    $kit = Elementor\Plugin::$instance->kits_manager->create_default();
    update_option('elementor_active_kit', $kit);
}
$settings = (array) (get_post_meta($kit, '_elementor_page_settings', true) ?: []);
$settings['system_colors'] = [
    ['_id' => 'primary', 'title' => 'Principal', 'color' => $cfg['color']],
    ['_id' => 'secondary', 'title' => 'Secundario', 'color' => '#54595F'],
    ['_id' => 'text', 'title' => 'Texto', 'color' => '#1C2430'],
    ['_id' => 'accent', 'title' => 'Acento', 'color' => $cfg['accent']],
];
// Botones y enlaces del tema con los mismos colores, y un texto que se lea encima.
$settings += [
    'link_normal_color' => $cfg['color'], 'link_hover_color' => $cfg['color'],
    'button_background_background' => 'classic', 'button_background_color' => $cfg['accent'], 'button_text_color' => foundry_text_on($cfg['accent']),
    'button_hover_background_background' => 'classic', 'button_hover_background_color' => $cfg['color'], 'button_hover_text_color' => foundry_text_on($cfg['color']),
];
update_post_meta($kit, '_elementor_page_settings', $settings);
Elementor\Plugin::$instance->files_manager->clear_cache();
update_option('foundry_elementor_ready', 1);
WP_CLI::success('Elementor configurado con los colores del manifiesto');
