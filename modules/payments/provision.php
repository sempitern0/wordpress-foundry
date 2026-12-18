<?php

/**
 * Página de pagos con enlaces de Stripe (la ejecuta provision.sh con `wp eval-file -`).
 *
 * Recibe key=valor en $args: one_off, recurring, donation, portal (ya validados por
 * provision.sh), locale.
 * Sin enlaces crea las páginas en borrador. La primera vez que los hay las publica,
 * salvo que alguien haya editado el borrador; después no las toca.
 */
if (! defined('WP_CLI')) {
    exit(1);
}

/** @var array<int, string> $args */
$cfg = [];
foreach ($args as $arg) {
    [$key, $value] = array_pad(explode('=', $arg, 2), 2, '');
    $cfg[$key] = trim($value);
}

$links = array_filter(array_intersect_key($cfg, array_flip(['one_off', 'recurring', 'donation', 'portal'])));

if (get_option('foundry_payments_provisioned') === '1') {
    WP_CLI::success('Pagos: sin cambios');

    return;
}

// --- Contenido --------------------------------------------------------------------
$spanish = str_starts_with($cfg['locale'] ?? '', 'es');
$t = $spanish ? [
    'one_off' => ['Realizar un pago', 'Paga con tarjeta u otros métodos disponibles.', 'Pagar'],
    'recurring' => ['Cuota periódica', 'El cobro se repite automáticamente hasta que canceles la cuota.', 'Suscribirme'],
    'donation' => ['Hacer una donación', 'Elige el importe que quieras aportar.', 'Donar'],
    'portal' => ['Gestionar mi cuota', 'Cambia tu tarjeta, consulta tus recibos o cancela la cuota.', 'Gestionar'],
    'note' => 'El pago se hace en la página segura de Stripe. Esta web no recibe ni guarda los datos de tu tarjeta.',
    'empty' => 'Faltan los enlaces de pago: ponlos en foundry.conf (PAYMENTS_*_URL) y ejecuta bin/foundry provision.',
    'page' => ['Pagos', 'pagos'],
    'thanks' => ['Gracias', 'gracias', 'Gracias. Si tienes cualquier duda sobre tu pago, escríbenos.'],
] : [
    'one_off' => ['Make a payment', 'Pay by card or any other available method.', 'Pay'],
    'recurring' => ['Recurring fee', 'You will be charged automatically until you cancel.', 'Subscribe'],
    'donation' => ['Make a donation', 'Choose the amount you want to give.', 'Donate'],
    'portal' => ['Manage my subscription', 'Change your card, see your receipts or cancel.', 'Manage'],
    'note' => 'Payments are made on Stripe\'s secure page. This site never receives or stores your card details.',
    'empty' => 'Payment links are missing: add them to foundry.conf (PAYMENTS_*_URL) and run bin/foundry provision.',
    'page' => ['Payments', 'payments'],
    'thanks' => ['Thank you', 'thank-you', 'Thank you. If you have any questions about your payment, get in touch.'],
];
$paragraph = static fn(string $text): string => "<!-- wp:paragraph -->\n<p>{$text}</p>\n<!-- /wp:paragraph -->";
$blocks = [];
foreach ($links as $key => $url) {
    [$title, $text, $button] = $t[$key];
    $blocks[] = "<!-- wp:heading -->\n<h2 class=\"wp-block-heading\">{$title}</h2>\n<!-- /wp:heading -->";
    $blocks[] = $paragraph($text);
    $blocks[] = "<!-- wp:buttons -->\n<div class=\"wp-block-buttons\"><!-- wp:button -->\n<div class=\"wp-block-button\"><a class=\"wp-block-button__link wp-element-button\" href=\"{$url}\">{$button}</a></div>\n<!-- /wp:button --></div>\n<!-- /wp:buttons -->";
}
$blocks[] = $paragraph($links === [] ? $t['empty'] : $t['note']);
$content = implode("\n\n", $blocks);

// --- Páginas ----------------------------------------------------------------------
// foundry_payments_pages: id de cada página creada aquí y huella de su borrador.
$pages = (array) get_option('foundry_payments_pages', []);
$changes = 0;
foreach ([
    'page' => [...$t['page'], $content],
    'thanks' => [$t['thanks'][0], $t['thanks'][1], $paragraph($t['thanks'][2])],
] as $key => [$title, $slug, $body]) {
    $status = $links === [] ? 'draft' : 'publish';

    if (! isset($pages[$key])) {
        if (get_page_by_path($slug)) {
            WP_CLI::warning("Ya existe /{$slug}/: no se toca. Pon en ella los enlaces de pago desde el editor");

            continue;
        }
        $id = wp_insert_post([
            'post_type' => 'page', 'post_status' => $status, 'comment_status' => 'closed',
            'post_title' => $title, 'post_name' => $slug, 'post_content' => $body,
        ], true);
        if (is_wp_error($id)) {
            WP_CLI::error("Página /{$slug}/: " . $id->get_error_message());
        }
        if ($key === 'thanks') {
            update_post_meta($id, '_genesis_noindex', 1); // The SEO Framework: fuera de buscadores y sitemap
        }
        WP_CLI::log("  página /{$slug}/" . ($status === 'draft' ? ' (borrador: faltan los enlaces)' : ''));
    } elseif ($links !== []) {
        // Estaba en borrador a la espera de los enlaces.
        $id = $pages[$key]['id'];
        $post = get_post($id);
        if (! $post || $post->post_status !== 'draft' || md5($post->post_content) !== $pages[$key]['hash']) {
            WP_CLI::warning("/{$slug}/ se ha editado o borrado: no se toca. Pon los enlaces de pago desde el editor");

            continue;
        }
        wp_update_post(['ID' => $id, 'post_name' => $slug, 'post_status' => 'publish', 'post_content' => $body]);
        WP_CLI::log("  página /{$slug}/ publicada");
    } else {
        continue;
    }
    $pages[$key] = ['id' => $id, 'hash' => md5((string) get_post($id)->post_content)];
    $changes++;
}
update_option('foundry_payments_pages', $pages, false);

if ($links !== []) {
    update_option('foundry_payments_provisioned', '1', false);
}
WP_CLI::success($changes ? "Pagos: {$changes} cambios" : 'Pagos: sin cambios');
