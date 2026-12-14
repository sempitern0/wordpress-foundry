<?php

/**
 * Plugin Name:  Foundry Branding
 * Description:  Marca blanca: el login y el panel llevan el logo y los colores del cliente en lugar de los de WordPress.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 *
 * Los colores salen de BRAND_COLOR y BRAND_ACCENT (foundry.conf), que
 * `bin/foundry provision` guarda en la opción foundry_brand. El logo es el del
 * sitio (o su icono). Desactivar: add_filter('foundry_branding', '__return_false');
 */

if (! defined('ABSPATH')) {
    exit;
}

/** @return array{color: string, accent: string, on_color: string, on_accent: string} */
function foundry_brand(): array
{
    $saved = (array) get_option('foundry_brand', []);
    $color = sanitize_hex_color($saved['color'] ?? '') ?: '#1d2327';
    $accent = sanitize_hex_color($saved['accent'] ?? '') ?: '#2271b1';

    return ['color' => $color, 'accent' => $accent, 'on_color' => foundry_text_on($color), 'on_accent' => foundry_text_on($accent)];
}

/** Blanco o casi negro: el que mejor se lee sobre el color (contraste WCAG). */
function foundry_text_on(string $hex): string
{
    $hex = ltrim($hex, '#');
    if (strlen($hex) === 3) {
        $hex = $hex[0] . $hex[0] . $hex[1] . $hex[1] . $hex[2] . $hex[2];
    }
    [$r, $g, $b] = array_map(static function (string $part): float {
        $c = hexdec($part) / 255;

        return $c <= 0.03928 ? $c / 12.92 : (($c + 0.055) / 1.055) ** 2.4;
    }, str_split($hex, 2));
    $luminance = 0.2126 * $r + 0.7152 * $g + 0.0722 * $b;

    return 1.05 / ($luminance + 0.05) >= ($luminance + 0.05) / 0.0605 ? '#ffffff' : '#101418';
}

add_action('init', static function (): void {
    if (! apply_filters('foundry_branding', true)) {
        return;
    }

    // El icono del cliente tiene prioridad en la web, el acceso y el escritorio.
    $defaultIcons = static function (): void {
        if (has_site_icon() || is_customize_preview()) {
            return;
        }

        foreach ([32, 192, 512] as $size) {
            printf('<link rel="icon" sizes="%1$dx%1$d" href="%2$s">' . PHP_EOL, $size, esc_url(home_url("/icon-{$size}.png")));
        }
        printf('<link rel="apple-touch-icon" sizes="180x180" href="%s">' . PHP_EOL, esc_url(home_url('/apple-touch-icon.png')));
        printf('<link rel="icon" type="image/svg+xml" sizes="any" href="%s">' . PHP_EOL, esc_url(home_url('/foundry.svg')));
    };
    foreach (['wp_head', 'login_head', 'admin_head'] as $hook) {
        add_action($hook, $defaultIcons, 100);
    }

    /* ---- Login ---- */
    add_filter('login_headerurl', static fn(): string => home_url('/'));
    add_filter('login_headertext', static fn(): string => get_bloginfo('name'));
    add_action('login_enqueue_scripts', static function (): void {
        ['color' => $color, 'accent' => $accent, 'on_color' => $on_color, 'on_accent' => $on_accent] = foundry_brand();
        $logo = esc_url((string) (wp_get_attachment_image_url((int) get_theme_mod('custom_logo'), 'medium') ?: get_site_icon_url(192)));
        // Sin logo todavía: el nombre de la web.
        $header = $logo
            ? "background:url({$logo}) center/contain no-repeat;width:220px;height:140px"
            : "background:none;width:auto;height:auto;text-indent:0;font-size:26px;font-weight:600;color:{$color}";
        echo <<<CSS
            <style>
            body.login{--wp-admin-theme-color:{$color};--wp-admin-theme-color-darker-10:{$color};--wp-admin-theme-color-darker-20:{$color}}
            body.login::before{content:"";position:fixed;inset:0 0 auto 0;height:6px;background:linear-gradient(90deg,{$color},{$accent})}
            #login h1 a{{$header}}
            .login form{border:0;border-radius:4px;box-shadow:0 8px 30px rgba(0,0,0,.1)}
            body.login.wp-core-ui .button-primary{background:{$color};border-color:{$color};color:{$on_color}}
            body.login.wp-core-ui .button-primary:hover,body.login.wp-core-ui .button-primary:focus{background:{$accent};border-color:{$accent};color:{$on_accent}}
            </style>
            CSS;
    });

    /* ---- Panel ---- */
    $css = static function (): void {
        ['color' => $color, 'accent' => $accent, 'on_color' => $on_color, 'on_accent' => $on_accent] = foundry_brand();
        echo <<<CSS
            <style>
            body.wp-admin{--wp-admin-theme-color:{$color};--wp-admin-theme-color-darker-10:{$color};--wp-admin-theme-color-darker-20:{$color}}
            #wpadminbar,#adminmenu,#adminmenuback,#adminmenuwrap{background:{$color}}
            #wpadminbar .ab-item,#wpadminbar a.ab-item,#adminmenu a,#adminmenu div.wp-menu-image::before,#collapse-button{color:{$on_color}}
            #adminmenu .wp-submenu,#adminmenu li.wp-has-current-submenu .wp-submenu{background:color-mix(in srgb,{$color} 85%,#000)}
            #adminmenu .wp-submenu a{color:#fff}
            #adminmenu li.menu-top:hover,#adminmenu li.opensub>a.menu-top,#adminmenu li>a.menu-top:focus,
            #adminmenu li.current a.menu-top,#adminmenu li.wp-has-current-submenu a.wp-has-current-submenu{background:{$accent};color:{$on_accent}}
            #adminmenu li.menu-top:hover div.wp-menu-image::before,#adminmenu li.menu-top:hover>a,
            #adminmenu li.current div.wp-menu-image::before,#adminmenu li.wp-has-current-submenu div.wp-menu-image::before{color:{$on_accent}}
            body.wp-admin.wp-core-ui .button-primary{background:{$color};border-color:{$color};color:{$on_color}}
            body.wp-admin.wp-core-ui .button-primary:hover{background:{$accent};border-color:{$accent};color:{$on_accent}}
            </style>
            CSS;
    };
    add_action('admin_head', $css);
    add_action('wp_head', static function () use ($css): void {
        if (is_admin_bar_showing()) {
            $css();
        }
    });

    add_action('admin_bar_menu', static fn(WP_Admin_Bar $bar) => $bar->remove_node('wp-logo'), 999);
    add_filter('admin_footer_text', static fn(): string => '© ' . wp_date('Y') . ' ' . esc_html(get_bloginfo('name')));
    add_filter('update_footer', static fn(): string => '', 11);

    /* ---- Escritorio: solo lo que sirve al cliente ---- */
    add_action('wp_dashboard_setup', static function (): void {
        remove_action('welcome_panel', 'wp_welcome_panel');
        remove_meta_box('dashboard_primary', 'dashboard', 'side');
        remove_meta_box('dashboard_site_health', 'dashboard', 'normal');
    }, 99);
});
