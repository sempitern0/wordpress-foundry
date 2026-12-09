<?php

/**
 * Configuration overrides for WP_ENV === 'development'
 */

use Roots\WPConfig\Config;

use function Env\env;

Config::define('SAVEQUERIES', true);
Config::define('WP_DEBUG', true);
// Errores en pantalla solo en el navegador. En WP-CLI van a debug.log: si se
// imprimen, WordPress rechaza activar un plugin por «salida inesperada» (le
// pasa a WooCommerce en su primera activación) y ensucian la salida de los
// comandos.
$foundry_cli = defined('WP_CLI') && WP_CLI;
Config::define('WP_DEBUG_DISPLAY', ! $foundry_cli);
Config::define('WP_DEBUG_LOG', env('WP_DEBUG_LOG') ?? true);
Config::define('WP_DISABLE_FATAL_ERROR_HANDLER', true);
Config::define('SCRIPT_DEBUG', true);
Config::define('DISALLOW_INDEXING', true);
Config::define('FORCE_SSL_ADMIN', false);

ini_set('display_errors', $foundry_cli ? '0' : '1');

// DISALLOW_FILE_MODS se mantiene en true (application.php): todo pasa por Composer.
