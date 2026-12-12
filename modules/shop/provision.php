<?php

/**
 * Configuración de la tienda (la ejecuta provision.sh con `wp eval-file -`).
 *
 * Recibe key=valor en $args: country, currency, payments, flat_rate, free_from.
 * Idempotente: compara antes de escribir y cuenta lo que cambia.
 */

if (! defined('WP_CLI') || ! function_exists('WC')) {
    fwrite(STDERR, "Requiere WP-CLI con WooCommerce activo\n");
    exit(1);
}

/** @var array<int, string> $args */
$cfg = [];
foreach ($args as $arg) {
    [$key, $value] = array_pad(explode('=', $arg, 2), 2, '');
    $cfg[$key] = trim($value);
}

/** IVA de España: clase de impuesto => [tipo, nombre]. '' es la clase estándar. */
const FOUNDRY_IVA = [
    '' => ['21.0000', 'IVA'],
    'reduced-rate' => ['10.0000', 'IVA reducido'],
    'superreducido' => ['4.0000', 'IVA superreducido'],
];

$changes = 0;
$set = static function (string $option, mixed $value) use (&$changes): void {
    if (get_option($option) !== $value) {
        update_option($option, $value);
        WP_CLI::log("  {$option}");
        $changes++;
    }
};

$fail = static function (string $message): never {
    WP_CLI::error($message);
};

if (! preg_match('/^[A-Z]{2}(:[A-Z0-9-]+)?$/', $cfg['country'] ?? '')) {
    $fail("SHOP_COUNTRY no válido: '{$cfg['country']}' (p. ej. ES:M)");
}
if (! preg_match('/^[A-Z]{3}$/', $cfg['currency'] ?? '')) {
    $fail("SHOP_CURRENCY no válida: '{$cfg['currency']}' (p. ej. EUR)");
}
foreach (['flat_rate' => 'SHOP_FLAT_RATE', 'free_from' => 'SHOP_FREE_FROM'] as $key => $name) {
    if (($cfg[$key] ?? '') !== '' && ! preg_match('/^\d+(\.\d{1,2})?$/', $cfg[$key])) {
        $fail("{$name} no válido: '{$cfg[$key]}' (importe con punto decimal, p. ej. 4.95)");
    }
}

// --- 1. Páginas (tienda, carrito y checkout por bloques, mi cuenta) ------------
WC_Install::create_pages();

// --- 2. Tienda, moneda, formato e impuestos -------------------------------------
$set('woocommerce_default_country', $cfg['country']);
$set('woocommerce_currency', $cfg['currency']);
$set('woocommerce_currency_pos', 'right_space');
$set('woocommerce_price_thousand_sep', '.');
$set('woocommerce_price_decimal_sep', ',');
$set('woocommerce_price_num_decimals', '2');
$set('woocommerce_weight_unit', 'kg');
$set('woocommerce_dimension_unit', 'cm');
$set('woocommerce_calc_taxes', 'yes');
$set('woocommerce_prices_include_tax', 'yes');
$set('woocommerce_tax_based_on', 'shipping');
$set('woocommerce_tax_display_shop', 'incl');
$set('woocommerce_tax_display_cart', 'incl');
$set('woocommerce_tax_total_display', 'single');
$set('woocommerce_shipping_tax_class', 'inherit');

// Sin asistente ni lista de tareas (las tareas proponen instalar extensiones).
$set('woocommerce_onboarding_profile', ['skipped' => true]);
$set('woocommerce_task_list_hidden', 'yes');
$set('woocommerce_show_marketplace_suggestions', 'no');

// «Próximamente»: fuera en desarrollo y staging; en producción se lanza a mano.
if (wp_get_environment_type() !== 'production') {
    $set('woocommerce_coming_soon', 'no');
}

// --- 3. Tipos de IVA ------------------------------------------------------------
if (! in_array('superreducido', WC_Tax::get_tax_class_slugs(), true)) {
    WC_Tax::create_tax_class('Superreducido', 'superreducido');
    WP_CLI::log('  clase de impuesto Superreducido');
    $changes++;
}
// WooCommerce crea «Reduced rate» en el idioma de la web, con otro slug. Un slug que
// no existe cuenta como clase estándar: el 10 % acabaría pisando el 21 %.
$reduced = array_values(array_intersect(
    ['reduced-rate', sanitize_title(__('Reduced rate', 'woocommerce')), 'tasa-reducida'],
    WC_Tax::get_tax_class_slugs(),
))[0] ?? null;
if ($reduced === null) {
    WC_Tax::create_tax_class('Reduced rate', 'reduced-rate');
    $reduced = 'reduced-rate';
}
foreach (FOUNDRY_IVA as $class => [$rate, $name]) {
    $class = $class === 'reduced-rate' ? $reduced : $class;
    $existing = array_filter(
        WC_Tax::get_rates_for_tax_class($class),
        static fn(object $r): bool => $r->tax_rate_country === 'ES',
    );
    $data = [
        'tax_rate_country' => 'ES',
        'tax_rate_state' => '',
        'tax_rate' => $rate,
        'tax_rate_name' => $name,
        'tax_rate_priority' => 1,
        'tax_rate_compound' => 0,
        'tax_rate_shipping' => $class === '' ? 1 : 0,
        'tax_rate_order' => 0,
        'tax_rate_class' => $class,
    ];
    if (! $existing) {
        WC_Tax::_insert_tax_rate($data);
        WP_CLI::log("  {$name} {$rate} %");
        $changes++;
        continue;
    }
    $current = reset($existing);
    if ($current->tax_rate !== $rate || $current->tax_rate_name !== $name) {
        WC_Tax::_update_tax_rate((int) $current->tax_rate_id, $data);
        WP_CLI::log("  {$name} {$rate} %");
        $changes++;
    }
}

// --- 4. Envío: zona España ------------------------------------------------------
$zone = null;
foreach (WC_Shipping_Zones::get_zones() as $z) {
    if ($z['zone_name'] === 'España') {
        $zone = new WC_Shipping_Zone($z['id']);
        break;
    }
}
if (! $zone) {
    $zone = new WC_Shipping_Zone();
    $zone->set_zone_name('España');
    $zone->add_location('ES', 'country');
    $zone->save();
    WP_CLI::log('  zona de envío España');
    $changes++;
}

/**
 * Deja un método de la zona con estos ajustes, o desactivado si $settings es null.
 *
 * @param array<string, string>|null $settings
 */
$method = static function (string $type, ?array $settings) use ($zone, &$changes): void {
    global $wpdb;
    $instance = null;
    foreach ($zone->get_shipping_methods() as $m) {
        if ($m->id === $type) {
            $instance = $m;
            break;
        }
    }
    if ($settings === null) {
        if ($instance && $instance->is_enabled()) {
            $wpdb->update("{$wpdb->prefix}woocommerce_shipping_zone_methods", ['is_enabled' => 0], ['instance_id' => $instance->instance_id]);
            WP_CLI::log("  {$type} desactivado");
            $changes++;
        }

        return;
    }
    if (! $instance) {
        $id = $zone->add_shipping_method($type);
        $instance = WC_Shipping_Zones::get_shipping_method($id);
        WP_CLI::log("  {$type} añadido");
        $changes++;
    }
    $option = $instance->get_instance_option_key();
    $new = array_merge((array) get_option($option, []), $settings);
    if (get_option($option) !== $new) {
        update_option($option, $new);
        WP_CLI::log("  {$type}: " . wp_json_encode($settings));
        $changes++;
    }
    if (! $instance->is_enabled()) {
        $wpdb->update("{$wpdb->prefix}woocommerce_shipping_zone_methods", ['is_enabled' => 1], ['instance_id' => $instance->instance_id]);
        $changes++;
    }
};

// Los costes de envío de WooCommerce van sin IVA: el manifiesto los da con IVA.
$standard = (float) FOUNDRY_IVA[''][0];
$method('flat_rate', $cfg['flat_rate'] === '' ? null : [
    'title' => 'Envío estándar',
    'tax_status' => 'taxable',
    'cost' => (string) round((float) $cfg['flat_rate'] / (1 + $standard / 100), 4),
]);
$method('free_shipping', $cfg['free_from'] === '' ? null : [
    'title' => 'Envío gratis',
    'requires' => 'min_amount',
    'min_amount' => $cfg['free_from'],
    'ignore_discounts' => 'no',
]);

// --- 5. Pasarelas ---------------------------------------------------------------
$wanted = preg_split('/\s+/', $cfg['payments'] ?? '', -1, PREG_SPLIT_NO_EMPTY);
$gateways = WC()->payment_gateways()->payment_gateways();
foreach (array_diff($wanted, array_keys($gateways)) as $unknown) {
    $fail("SHOP_PAYMENTS: la pasarela '{$unknown}' no existe. Disponibles: " . implode(' ', array_keys($gateways)));
}
foreach ($gateways as $id => $gateway) {
    $enabled = in_array($id, $wanted, true) ? 'yes' : 'no';
    $option = $gateway->get_option_key();
    $current = (array) get_option($option, []);
    if (($current['enabled'] ?? 'no') !== $enabled) {
        update_option($option, array_merge($current, ['enabled' => $enabled]));
        WP_CLI::log("  pasarela {$id}: {$enabled}");
        $changes++;
    }
}

// --- 6. HPOS (tablas propias de pedidos) ----------------------------------------
if (! Automattic\WooCommerce\Utilities\OrderUtil::custom_orders_table_usage_is_enabled()) {
    WP_CLI::warning('HPOS no está activo: actívalo con `wp wc hpos enable` (sincroniza los pedidos existentes)');
}

WP_CLI::success($changes ? "Tienda configurada ({$changes} cambios)" : 'Tienda ya configurada: sin cambios');
