<?php

/**
 * Plugin Name:  Foundry Shop
 * Description:  WooCommerce sin ruido: sin asistente, marketplace, sugerencias, promociones ni seguimiento.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 *
 * Lo instala el módulo shop (modules/shop). La configuración de la tienda
 * (IVA, envío, pasarelas) la aplica modules/shop/provision.sh.
 */

if (! defined('ABSPATH')) {
    exit;
}

// Con DISALLOW_FILE_MODS no se pueden instalar extensiones: fuera todo lo que
// las ofrece o promociona.
add_filter('woocommerce_allow_marketplace_suggestions', '__return_false');
add_filter('woocommerce_helper_suppress_admin_notices', '__return_true');
add_filter('woocommerce_admin_features', static function (array $features): array {
    return array_values(array_diff($features, [
        'marketing',
        'remote-inbox-notifications',
        'remote-free-extensions',
        'payment-gateway-suggestions',
        'shipping-label-banner',
        'wc-pay-promotion',
        'wc-pay-welcome-page',
    ]));
});
add_action('admin_menu', static function (): void {
    remove_submenu_page('woocommerce', 'wc-admin&path=/extensions');
    remove_submenu_page('woocommerce', 'wc-addons');
}, PHP_INT_MAX);

// Sin saltar al asistente tras activar la tienda. Además de molestar, la redirección
// cortaba el siguiente `wp plugin activate` con código 0 y sin activar el plugin.
add_filter('woocommerce_prevent_automatic_wizard_redirect', '__return_true');

// Sin seguimiento de uso, aunque alguien lo active en los ajustes.
add_filter('pre_option_woocommerce_allow_tracking', static fn(): string => 'no');
