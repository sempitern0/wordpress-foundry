<?php

/**
 * Plugin Name:  Foundry Defaults
 * Description:  Estadísticas sin cookies, registro de actividad, fotos en WebP y limpieza del <head>. La política de privacidad depende de esto: por eso no se puede cambiar desde el panel.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 */

if (! defined('ABSPATH')) {
    exit;
}

/*
 * Estadísticas (Koko Analytics): sin cookies y sin terceros. Distingue visitantes
 * con un código que se calcula con una clave aleatoria que cambia cada día (la
 * cambia wp-cron: hace falta que funcione). No guarda la IP.
 */

// Sin fichero PHP propio en web/wp: cada despliegue lo borraría. Las visitas se
// registran por POST, así que una caché de páginas no las oculta.
defined('KOKO_ANALYTICS_CUSTOM_ENDPOINT') || define('KOKO_ANALYTICS_CUSTOM_ENDPOINT', false);

add_filter('koko_analytics_settings', static function (array $settings): array {
    if (($settings['tracking_method'] ?? 'cookie') === 'cookie') {
        $settings['tracking_method'] = 'fingerprint';
    }
    $settings['is_dashboard_public'] = 0;
    $settings['exclude_user_roles'] = array_keys(wp_roles()->roles); // el equipo no cuenta como visita

    return $settings;
});

// Registro de actividad del panel (Simple History).
add_filter('simple_history/db_purge_days_interval', static fn(): int => (int) apply_filters('foundry_history_days', 90));

// Las JPEG subidas se sirven en WebP: pesan menos y pierden los datos de cámara y GPS.
add_filter('image_editor_output_format', static function (array $formats): array {
    return apply_filters('foundry_webp_uploads', true) ? ['image/jpeg' => 'image/webp'] + $formats : $formats;
});

// Peso muerto del <head>: emojis (los navegadores ya los traen) y enlaces sin uso.
add_action('init', static function (): void {
    remove_action('wp_head', 'print_emoji_detection_script', 7);
    remove_action('wp_print_styles', 'print_emoji_styles');
    remove_action('wp_enqueue_scripts', 'wp_enqueue_emoji_styles');
    remove_action('wp_head', 'rsd_link');
    remove_action('wp_head', 'wp_shortlink_wp_head');
});
