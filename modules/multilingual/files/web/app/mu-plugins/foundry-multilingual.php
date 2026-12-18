<?php

/**
 * Plugin Name:  Foundry Multilingual
 * Description:  Polylang sin cookies para los visitantes: el idioma lo da la URL.
 * Version:      1.0.0
 * Author:       sempitern0
 * License:      MIT
 *
 * Lo instala el módulo multilingual (modules/multilingual). Los idiomas los da de
 * alta modules/multilingual/provision.sh.
 */

if (! defined('ABSPATH')) {
    exit;
}

// Con las URLs por carpeta (/en/…) y sin detectar el idioma del navegador, que es
// como lo deja provision.sh, Polylang no usa esta cookie para elegir idioma: la
// portada sin prefijo es siempre el principal. Sin ella, la portada sigue sin cookies.
if (! defined('PLL_COOKIE')) {
    define('PLL_COOKIE', false);
}

// Sin saltar al asistente de Polylang tras activarlo: durante 30 segundos la
// redirección cortaba cualquier `wp plugin …` con código 0 y sin hacer nada.
add_filter('pre_transient_pll_activation_redirect', static fn(): int => 0);
