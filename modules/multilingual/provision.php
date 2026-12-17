<?php

/**
 * Idiomas de Polylang (la ejecuta provision.sh con `wp eval-file -`).
 *
 * Recibe en $args los locales: el primero es el principal y el resto, los extra.
 * Idempotente: añade solo los que faltan, nunca borra uno ni cambia el principal
 * si ya hay idiomas, y asigna el principal al contenido que aún no tiene idioma.
 * URLs: Polylang usa por defecto /en/… para los extra y deja el principal sin prefijo.
 */
if (! defined('WP_CLI') || ! function_exists('PLL') || ! PLL() instanceof PLL_Admin_Base) {
    fwrite(STDERR, "Requiere WP-CLI con Polylang activo\n");
    exit(1);
}

/** @var array<int, string> $args */
$locales = array_values(array_filter($args));
$model = PLL()->model;
$changes = 0;

$existing = array_map(static fn(PLL_Language $language): string => $language->locale, $model->languages->get_list());

foreach ($locales as $order => $locale) {
    if (in_array($locale, $existing, true)) {
        continue;
    }

    $result = $model->languages->add(['locale' => $locale, 'term_group' => $order]);
    if (is_wp_error($result)) {
        WP_CLI::error("No se ha podido añadir el idioma {$locale}: " . $result->get_error_message());
    }
    WP_CLI::log("  idioma {$locale}");
    $changes++;
}

// Con la web ya en marcha, el principal lo decide el panel: aquí solo se avisa.
$default = $model->languages->get_default();
if ($default && $default->locale !== $locales[0]) {
    WP_CLI::warning("El idioma principal de Polylang es {$default->locale} y LOCALE dice {$locales[0]}: no se cambia");
}

// Páginas, entradas y categorías creadas antes del módulo pasan al idioma principal.
if ($model->get_objects_with_no_lang(1)) {
    $model->set_language_in_mass();
    WP_CLI::log('  contenido sin idioma → idioma principal');
    $changes++;
}

// Sin redirigir según el navegador: cada URL muestra siempre el mismo idioma.
if (PLL()->options['browser']) {
    PLL()->options['browser'] = false;
    $changes++;
}
PLL()->options->save();

if ($changes > 0) {
    flush_rewrite_rules();
}

WP_CLI::success($changes ? "Idiomas: {$changes} cambios" : 'Idiomas: sin cambios');
