<?php

/**
 * Plugin Name:  Foundry Contact
 * Description:  Contact Form 7: carga solo donde hay un formulario, trampa antispam en todos y enlace a la política de privacidad.
 * Version:      1.1.0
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

// Contact Form 7 se queda en «enviando», sin decir nada, si no hay conexión o el servidor
// no contesta. El texto escrito sigue en el formulario.
add_action('wpcf7_enqueue_scripts', static function (): void {
    $text = str_starts_with(determine_locale(), 'es')
        ? 'No se ha podido enviar. Comprueba tu conexión y vuelve a intentarlo: lo que has escrito sigue aquí.'
        : 'Your message could not be sent. Check your connection and try again: your text is still here.';
    wp_add_inline_script('contact-form-7', 'const foundryUnsent = ' . wp_json_encode($text) . ';' . <<<'JS'
const foundryShowUnsent = (form) => {
    form.wpcf7.status = 'failed'; // si sigue en «submitting», no deja reenviar
    form.dataset.status = 'failed';
    form.classList.remove('submitting');
    form.classList.add('failed');
    form.querySelectorAll('.wpcf7-response-output').forEach((box) => { box.textContent = foundryUnsent; });
    const live = form.closest('.wpcf7').querySelector('.screen-reader-response [role=status]');
    if (live) live.textContent = foundryUnsent;
};
document.addEventListener('submit', (event) => {
    if (navigator.onLine || !event.target.matches('.wpcf7 > form') || !event.target.wpcf7) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    foundryShowUnsent(event.target);
}, true);
// Sin red o con un error del servidor (429, 502…), el envío del plugin acaba en una promesa
// rechazada que nadie atiende: un objeto con «code» o la propia respuesta.
window.addEventListener('unhandledrejection', ({ reason }) => {
    const unsent = reason instanceof Response
        ? reason.url.includes('contact-form-7')
        : ['fetch_error', 'invalid_json'].includes(reason?.code);
    if (unsent) document.querySelectorAll('.wpcf7 > form[data-status=submitting]').forEach(foundryShowUnsent);
});
JS);
});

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
