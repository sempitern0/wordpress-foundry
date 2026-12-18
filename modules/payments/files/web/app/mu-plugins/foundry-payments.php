<?php

/**
 * Plugin Name:  Foundry Payments
 * Description:  En producción, oculta los botones con enlaces de prueba de Stripe: no cobran.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 *
 * Lo instala el módulo payments (modules/payments). El contenido se suele preparar
 * con enlaces de prueba y subirse después: sin esto, parecería que se ha pagado.
 */

if (! defined('ABSPATH')) {
    exit;
}

add_filter('render_block_core/button', static function (string $html): string {
    if (wp_get_environment_type() !== 'production' || ! preg_match('#https://(buy|donate|billing)\.stripe\.com/(p/login/)?test_#', $html)) {
        return $html;
    }

    return current_user_can('edit_pages')
        ? '<p><strong>Botón oculto: lleva un enlace de prueba de Stripe. Cámbialo por el definitivo.</strong></p>'
        : '';
});
