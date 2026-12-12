<?php

/**
 * Plugin Name:  Foundry Elementor
 * Description:  Elementor sin telemetría, sin IA (enviaría textos a terceros), sin Google Fonts y accesible.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 */

if (! defined('ABSPATH')) {
    exit;
}

add_filter('pre_option_elementor_allow_tracking', static fn(): string => 'no');
add_filter('pre_option_elementor_tracker_notice', static fn(): string => '1');
add_filter('pre_option_elementor_meta_generator_tag', static fn(): string => '1'); // sin versión visible
add_filter('get_user_option_elementor_enable_ai', static fn(): string => '0');

// Google Fonts manda la IP del visitante a Google. Las fuentes del cliente van en
// su tema, como .woff2 (ver docs/desarrollo.md).
add_filter('pre_option_elementor_google_font', static fn(): string => '0');

add_action('wp_dashboard_setup', static function (): void {
    remove_meta_box('e-dashboard-overview', 'dashboard', 'normal');
}, 99);

add_action('wp_head', static function (): void {
    // La foto de fondo de la primera sección es lo más grande que se ve al entrar.
    if (! is_singular()) {
        return;
    }
    $data = json_decode((string) get_post_meta(get_queried_object_id(), '_elementor_data', true), true);
    $hero = $data[0]['settings']['background_image']['url'] ?? '';
    if ($hero) {
        printf("<link rel=\"preload\" href=\"%s\" as=\"image\" fetchpriority=\"high\">\n", esc_url($hero));
    }
}, 1);

// La plantilla de ancho completo no trae <main>, y el enlace «Saltar al
// contenido» del tema necesita un destino.
add_action('elementor/page_templates/header-footer/before_content', static function (): void {
    echo '<main id="content" tabindex="-1">';
});
add_action('elementor/page_templates/header-footer/after_content', static function (): void {
    echo '</main>';
});
