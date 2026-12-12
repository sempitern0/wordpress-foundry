<?php

/**
 * Estadísticas, SEO, marca y formulario de contacto (lo ejecuta provision.sh con
 * `wp eval-file -`). Recibe clave=valor en $args: title, color, accent, locale.
 * Idempotente: solo rellena lo que está vacío.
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
$es = str_starts_with($cfg['locale'] ?? '', 'es');

// --- 1. Marca -------------------------------------------------------------------
update_option('foundry_brand', ['color' => $cfg['color'], 'accent' => $cfg['accent']]);

// --- 2. Estadísticas: sin cookies, totales de 24 meses ----------------------------
$koko = (array) get_option('koko_analytics_settings', []);
if (! get_option('foundry_koko_ready')) {
    update_option('koko_analytics_settings', array_merge($koko, [
        'tracking_method' => 'fingerprint', 'prune_data_after_months' => 24, 'is_dashboard_public' => 0,
    ]));
    if (class_exists(KokoAnalytics\Endpoint_Installer::class)) {
        (new KokoAnalytics\Endpoint_Installer())->uninstall();
    }
    delete_option('koko_analytics_use_custom_endpoint');
    do_action('koko_analytics_rotate_fingerprint_seed'); // crea la clave del día
    update_option('foundry_koko_ready', 1);
}
// El cliente (Editor) ve las visitas; los ajustes, solo un administrador.
get_role('editor')?->add_cap('view_koko_analytics');

// --- 3. SEO: datos de la empresa y sitemap ----------------------------------------
if (class_exists(The_SEO_Framework\Data\Plugin::class)) {
    $logo = (int) get_theme_mod('custom_logo');
    $seo = The_SEO_Framework\Data\Plugin::class;
    $new = [];
    foreach (['knowledge_name' => $cfg['title'], 'knowledge_logo_id' => $logo, 'knowledge_logo_url' => $logo ? (string) wp_get_attachment_url($logo) : ''] as $key => $value) {
        if ($value && ! $seo::get_option($key)) {
            $new[$key] = $value;
        }
    }
    if (! get_option('foundry_seo_ready')) {
        $new += [
            'author_noindex' => 1, // no publica nombres de usuario
            'sitemap_color_main' => ltrim($cfg['color'], '#'),
            'sitemap_color_accent' => ltrim($cfg['accent'], '#'),
        ];
    }
    if ($new && ! $seo::update_option($new) && $seo::is_upgrade_pending()) {
        WP_CLI::warning('The SEO Framework aún no está listo: repite bin/foundry provision');
    } else {
        update_option('foundry_seo_ready', 1);
    }
}

// --- 4. Formulario y página de contacto --------------------------------------------
// Solo la primera vez: si después se borran o se cambian, se respeta.
if (class_exists('WPCF7_ContactForm') && ! get_option('foundry_contact_form')) {
    $t = $es ? [
        'title' => 'Contacto', 'slug' => 'contacto', 'name' => 'Nombre', 'company' => 'Empresa', 'email' => 'Correo electrónico', 'phone' => 'Teléfono',
        'message' => '¿En qué podemos ayudarte?', 'optional' => '(opcional)', 'send' => 'Enviar mensaje', 'subject' => 'mensaje de', 'from' => 'Enviado desde',
        'accept' => 'He leído y acepto la política de privacidad.',
        'note' => '<strong>Protección de datos.</strong> Responsable: %s. Finalidad: responder a tu consulta. Base legal: tu consentimiento. No cedemos tus datos a terceros, salvo obligación legal. Puedes acceder a ellos, rectificarlos, suprimirlos y ejercer otros derechos como se explica en la política de privacidad.',
    ] : [
        'title' => 'Contact', 'slug' => 'contact', 'name' => 'Name', 'company' => 'Company', 'email' => 'Email', 'phone' => 'Phone',
        'message' => 'How can we help you?', 'optional' => '(optional)', 'send' => 'Send message', 'subject' => 'message from', 'from' => 'Sent from',
        'accept' => 'I have read and accept the privacy policy.',
        'note' => '<strong>Data protection.</strong> Controller: %s. Purpose: to answer your enquiry. Legal basis: your consent. See the privacy policy for your rights.',
    ];
    $form = WPCF7_ContactForm::get_template(['title' => $t['title']]);
    $form->set_properties([
        'form' => implode("\n\n", [
            "<label>{$t['name']}\n[text* nombre autocomplete:name]</label>",
            "<label>{$t['company']} {$t['optional']}\n[text empresa autocomplete:organization]</label>",
            "<label>{$t['email']}\n[email* correo autocomplete:email]</label>",
            "<label>{$t['phone']} {$t['optional']}\n[tel telefono autocomplete:tel]</label>",
            "<label>{$t['message']}\n[textarea* mensaje x6]</label>",
            '<small>' . sprintf($t['note'], esc_html($cfg['title'])) . '</small>',
            "[acceptance privacidad] {$t['accept']} [/acceptance]",
            "[submit \"{$t['send']}\"]",
        ]),
        'mail' => array_merge($form->prop('mail'), [
            'subject' => "[_site_title]: {$t['subject']} [nombre]",
            'recipient' => '[_site_admin_email]',
            'body' => "{$t['name']}: [nombre]\n{$t['company']}: [empresa]\n{$t['email']}: [correo]\n{$t['phone']}: [telefono]\n\n[mensaje]\n\n--\n{$t['from']} [_site_url]",
            'additional_headers' => 'Reply-To: [correo]',
        ]),
        'additional_settings' => 'acceptance_as_validation: on',
    ]);
    $form->save();
    update_option('foundry_contact_form', $form->id());
    WP_CLI::log("  formulario «{$t['title']}»");

    if (! get_page_by_path($t['slug'])) {
        wp_insert_post([
            'post_type' => 'page', 'post_status' => 'publish', 'post_title' => $t['title'], 'post_name' => $t['slug'], 'comment_status' => 'closed',
            'post_content' => "<!-- wp:shortcode -->\n" . $form->shortcode() . "\n<!-- /wp:shortcode -->",
        ]);
        WP_CLI::log("  página /{$t['slug']}/");
    }
}

WP_CLI::success('Base configurada');
