<?php

/**
 * Plugin Name:  Foundry Contact
 * Description:  Contact Form 7: carga solo donde hay un formulario, trampa antispam en todos y enlace a la política de privacidad.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 */

if (! defined('ABSPATH')) {
    exit;
}

// Estilos y scripts solo en las páginas con formulario. Busca el shortcode y el
// bloque en el contenido, y también en los datos de Elementor. Si el formulario
// está en otro sitio (pie, widget, plantilla): add_filter('foundry_contact_assets', '__return_true');
function foundry_contact_assets(): bool
{
    $post = get_queried_object();
    $found = $post instanceof WP_Post && preg_match(
        '/\[contact-form-7|wp:contact-form-7/',
        $post->post_content . get_post_meta($post->ID, '_elementor_data', true),
    );

    return (bool) apply_filters('foundry_contact_assets', (bool) $found);
}
add_filter('wpcf7_load_js', 'foundry_contact_assets');
add_filter('wpcf7_load_css', 'foundry_contact_assets');

add_filter('wpcf7_form_elements', static function (string $html): string {
    // En cuanto la política de privacidad esté publicada, el formulario la enlaza.
    $url = get_privacy_policy_url();
    if ($url && ! str_contains($html, esc_url($url))) {
        $link = '<a href="' . esc_url($url) . '" target="_blank">$0</a>';
        $html = (string) preg_replace('/política de privacidad|privacy policy/iu', $link, $html);
    }

    // Trampa: un campo que las personas no ven. Si llega relleno, es un robot.
    return $html . '<div aria-hidden="true" style="position:absolute;left:-9999px;width:1px;height:1px;overflow:hidden">'
        . '<input type="text" name="foundry-trap" tabindex="-1" autocomplete="off"></div>';
});
add_filter('wpcf7_spam', static fn(bool $spam): bool => $spam || ! empty($_POST['foundry-trap']));
