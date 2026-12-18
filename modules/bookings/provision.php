<?php

/**
 * Reservas con Simply Schedule Appointments (la ejecuta provision.sh con `wp eval-file -`).
 *
 * Recibe key=valor en $args: service, duration, days, hours, accent, locale.
 * La primera vez crea el servicio y la página de reservas; después no los toca:
 * horarios, servicios y avisos se cambian en el panel (Citas).
 */
if (! defined('WP_CLI') || ! function_exists('ssa')) {
    fwrite(STDERR, "Requiere WP-CLI con Simply Schedule Appointments activo\n");
    exit(1);
}

/** @var array<int, string> $args */
$cfg = [];
foreach ($args as $arg) {
    [$key, $value] = array_pad(explode('=', $arg, 2), 2, '');
    $cfg[$key] = trim($value);
}

$fail = static function (string $message): never {
    WP_CLI::error($message);
};

// --- Validación de los ajustes ----------------------------------------------------
$service = $cfg['service'] ?? '';
if ($service === '' || mb_strlen($service) > 80) {
    $fail('BOOKINGS_SERVICE: pon el nombre del servicio (hasta 80 caracteres)');
}
$duration = $cfg['duration'] ?? '';
if (! preg_match('/^\d{1,3}$/', $duration) || (int) $duration < 5 || (int) $duration > 480) {
    $fail("BOOKINGS_DURATION no válida: '{$duration}' (minutos, de 5 a 480)");
}
$weekdays = [1 => 'Monday', 2 => 'Tuesday', 3 => 'Wednesday', 4 => 'Thursday', 5 => 'Friday', 6 => 'Saturday', 7 => 'Sunday'];
$days = preg_split('/\s+/', $cfg['days'] ?? '', -1, PREG_SPLIT_NO_EMPTY);
if ($days === [] || array_diff($days, array_map('strval', array_keys($weekdays))) !== [] || count(array_unique($days)) !== count($days)) {
    $fail("BOOKINGS_DAYS no válido: '{$cfg['days']}' (números del 1, lunes, al 7, domingo)");
}
$blocks = [];
foreach (preg_split('/\s+/', $cfg['hours'] ?? '', -1, PREG_SPLIT_NO_EMPTY) as $range) {
    if (! preg_match('/^([01]\d|2[0-3]):([0-5]\d)-([01]\d|2[0-3]):([0-5]\d)$/', $range, $m) || $m[3] . $m[4] <= $m[1] . $m[2]) {
        $fail("BOOKINGS_HOURS no válido: '{$range}' (p. ej. 09:00-14:00)");
    }
    $blocks[] = ['time_start' => "{$m[1]}:{$m[2]}:00", 'time_end' => "{$m[3]}:{$m[4]}:00"];
}
if ($blocks === []) {
    $fail('BOOKINGS_HOURS está vacío: pon al menos un tramo (p. ej. 09:00-14:00)');
}

// Con la marca puesta manda el panel: renombrar o borrar la página o el servicio no los recrea.
if (get_option('foundry_bookings_provisioned') === '1') {
    WP_CLI::success('Reservas: sin cambios');

    return;
}

// Las altas pasan por la API REST del plugin, con sus mismas validaciones que el panel.
$admin = get_users(['role' => 'administrator', 'number' => 1, 'orderby' => 'ID', 'fields' => 'ID']);
wp_set_current_user((int) ($admin[0] ?? 0));
$rest = static function (string $method, string $route, array $body) use ($fail): void {
    $request = new WP_REST_Request($method, $route);
    $request->set_body_params($body);
    $response = rest_do_request($request);
    if ($response->is_error()) {
        $fail("{$route}: " . $response->as_error()->get_error_message());
    }
};
$changes = 0;

// --- 1. Primer servicio (solo si aún no hay ninguno) ------------------------------
if (ssa()->appointment_type_model->query(['number' => 1, 'status' => ['publish', 'draft']]) === []) {
    $availability = [];
    foreach ($weekdays as $number => $day) {
        $availability[$day] = in_array((string) $number, $days, true) ? $blocks : [];
    }
    $rest('POST', '/ssa/v1/appointment_types', [
        'title' => $service,
        'slug' => sanitize_title($service),
        'duration' => (int) $duration,
        'availability_increment' => (int) $duration,
        'availability_type' => 'available_blocks',
        'availability' => $availability,
        'capacity' => 1,
        'capacity_type' => 'individual',
        // Citas presenciales: se muestran en la hora del negocio, no en la del visitante.
        'timezone_style' => 'locked',
        'label_id' => 1,
        'booking_layout' => 'week',
        'status' => 'publish',
    ]);
    WP_CLI::log("  servicio «{$service}» ({$duration} min)");
    $changes++;
}

// --- 2. Color de marca -------------------------------------------------------------
if (preg_match('/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i', $cfg['accent'] ?? '', $hex)) {
    [$r, $g, $b] = array_map('hexdec', array_slice($hex, 1));
    $result = ssa()->settings->update_section('styles', ['accent_color' => "rgba({$r}, {$g}, {$b}, 1)"]);
    if (is_wp_error($result)) {
        $fail('Color de las reservas: ' . $result->get_error_message());
    }
    WP_CLI::log('  color de las reservas');
    $changes++;
}

// --- 3. Página de reservas --------------------------------------------------------
$spanish = str_starts_with($cfg['locale'] ?? '', 'es');
$slug = $spanish ? 'reservar' : 'book';
if (! get_page_by_path($slug)) {
    $id = wp_insert_post([
        'post_type' => 'page',
        'post_status' => 'publish',
        'post_title' => $spanish ? 'Reservar cita' : 'Book an appointment',
        'post_name' => $slug,
        'post_content' => "<!-- wp:shortcode -->\n[ssa_booking]\n<!-- /wp:shortcode -->",
    ], true);
    if (is_wp_error($id)) {
        $fail('Página de reservas: ' . $id->get_error_message());
    }
    WP_CLI::log("  página /{$slug}/");
    $changes++;
}

update_option('foundry_bookings_provisioned', '1', false);
WP_CLI::success("Reservas: {$changes} cambios");
