<?php

/**
 * WordPress carga este fichero cuando no puede conectar con la base de datos, en lugar
 * de su aviso sin estilo. Responde 500, no 503: así el health check de bin/deploy lo
 * cuenta como caída y vuelve atrás, y nginx sirve la última copia de la página.
 */
if (PHP_SAPI === 'cli') {
    fwrite(STDERR, "Error establishing a database connection\n");
    exit(1);
}

http_response_code(500);
header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store');
header('Retry-After: 60');
readfile(__DIR__ . '/unavailable.html');
exit;
