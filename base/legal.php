<?php

/**
 * Borradores del aviso legal y de la política de privacidad (España: LSSI, RGPD
 * y LOPDGDD). Lo ejecuta provision.sh con `wp eval-file -`. Recibe clave=valor en
 * $args: title, modules.
 *
 * Describe lo que trae la plantilla (estadísticas sin cookies, formulario,
 * registros). Si el proyecto añade mapas, vídeos, publicidad o cualquier servicio
 * de terceros, hay que cambiarla. Lo que va entre corchetes lo tiene que dar el
 * cliente, y el texto final lo revisa su asesoría.
 * No toca una página publicada ni un borrador editado a mano.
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
$shop = in_array('shop', explode(' ', $cfg['modules'] ?? ''), true);

/** Texto sencillo → bloques: «## » título, «- » lista, resto párrafos. */
function foundry_legal_blocks(string $text): string
{
    $out = '';
    foreach (preg_split('/\n\s*\n/', trim($text)) as $chunk) {
        if (str_starts_with($chunk, '## ')) {
            $out .= "<!-- wp:heading -->\n<h2 class=\"wp-block-heading\">" . substr($chunk, 3) . "</h2>\n<!-- /wp:heading -->\n\n";
        } elseif (str_starts_with($chunk, '- ')) {
            $items = array_map(static fn(string $l): string => "<!-- wp:list-item -->\n<li>" . substr(trim($l), 2) . "</li>\n<!-- /wp:list-item -->", explode("\n", $chunk));
            $out .= "<!-- wp:list -->\n<ul class=\"wp-block-list\">" . implode("\n\n", $items) . "</ul>\n<!-- /wp:list -->\n\n";
        } else {
            $out .= "<!-- wp:paragraph -->\n<p>" . str_replace("\n", ' ', $chunk) . "</p>\n<!-- /wp:paragraph -->\n\n";
        }
    }

    return trim($out);
}

$aviso = <<<'TXT'
    ## 1. Titular de la web

    En cumplimiento del artículo 10 de la Ley 34/2002, de servicios de la sociedad de la información y de comercio electrónico (LSSI), se informa de los datos del titular de esta web:

    - <strong>Denominación social:</strong> [Razón social completa]
    - <strong>Nombre comercial:</strong> __TITULO__
    - <strong>NIF:</strong> [NIF]
    - <strong>Domicilio social:</strong> [Dirección completa]
    - <strong>Correo electrónico:</strong> [Correo de contacto]
    - <strong>Teléfono:</strong> [Teléfono]
    - <strong>Datos registrales:</strong> inscrita en el Registro Mercantil de [provincia], tomo [—], folio [—], hoja [—]
    - <strong>Autorización administrativa:</strong> [número y organismo, o eliminar esta línea si no procede]

    ## 2. Objeto

    Esta web ofrece información sobre la actividad de __TITULO__ y un medio para ponerse en contacto. __OBJETO__

    ## 3. Condiciones de uso

    El acceso a la web es libre y gratuito. Quien la utiliza se compromete a hacerlo conforme a la ley, a facilitar información veraz en el formulario de contacto y a no realizar acciones que puedan dañar la web o impedir su funcionamiento.

    ## 4. Propiedad intelectual e industrial

    Los textos, imágenes, logotipos, marcas y el diseño de esta web pertenecen a su titular o se utilizan con autorización. No se permite su reproducción, distribución o transformación con fines comerciales sin permiso previo por escrito, salvo en los casos que la ley autoriza.

    ## 5. Responsabilidad

    El titular procura que la información de la web sea correcta y esté actualizada, pero su contenido es general y no constituye una oferta vinculante. Las condiciones de cada servicio son las que se acuerden por escrito con el cliente.

    El titular no responde de las interrupciones del servicio por causas ajenas a su control. Si la web enlaza a páginas de terceros, el titular no controla sus contenidos; si tiene conocimiento efectivo de que alguno es ilícito, retirará el enlace.

    ## 6. Protección de datos y cookies

    El tratamiento de los datos personales y el uso de cookies se explican en la política de privacidad.

    ## 7. Legislación aplicable

    Este aviso legal se rige por la legislación española. Las controversias se someterán a los juzgados y tribunales de [ciudad], salvo que la ley establezca otro fuero.

    Última actualización: [fecha de publicación].
    TXT;

$privacidad = <<<'TXT'
    Esta política explica qué datos personales trata esta web, para qué y qué derechos tienes. Se aplica el Reglamento (UE) 2016/679 (RGPD) y la Ley Orgánica 3/2018, de protección de datos personales y garantía de los derechos digitales (LOPDGDD).

    ## 1. Responsable del tratamiento

    - <strong>Responsable:</strong> [Razón social completa] (__TITULO__), NIF [NIF]
    - <strong>Domicilio:</strong> [Dirección completa]
    - <strong>Correo para protección de datos:</strong> [Correo]
    - <strong>Delegado de protección de datos:</strong> [contacto, o eliminar esta línea si no hay]

    ## 2. Qué datos tratamos, para qué y con qué base legal

    <strong>Formulario de contacto.</strong> Tratamos tu nombre, correo electrónico y el mensaje, que son necesarios para responderte, y la empresa y el teléfono si decides indicarlos. Los usamos solo para atender tu consulta y, en su caso, preparar una propuesta. La base legal es tu consentimiento (artículo 6.1.a del RGPD) y, cuando pides una propuesta, la aplicación de medidas precontractuales a petición tuya (artículo 6.1.b).

    __PEDIDOS__

    <strong>Seguridad de la web.</strong> El servidor registra la dirección IP, la fecha y la página solicitada, y la web anota los intentos fallidos de acceso al panel de administración. La base legal es nuestro interés legítimo en proteger la web frente a fallos y ataques (artículo 6.1.f).

    <strong>Estadísticas de visitas.</strong> Contamos las visitas con una herramienta instalada en nuestro propio servidor, sin cookies y sin enviar datos a terceros. Para no contar dos veces a la misma persona en un mismo día, la web calcula un código a partir de la dirección IP, el navegador y una clave aleatoria que se borra y cambia cada día. No guardamos la dirección IP en las estadísticas ni podemos reconocerte de un día a otro. Solo conservamos totales: páginas vistas, número de visitas y web de procedencia. La base legal es nuestro interés legítimo en saber si la web es útil (artículo 6.1.f), y puedes oponerte escribiéndonos.

    No usamos tus datos para enviarte publicidad, no elaboramos perfiles y no tomamos decisiones automatizadas.

    ## 3. Cuánto tiempo los conservamos

    - <strong>Consultas:</strong> el tiempo necesario para atenderlas y, después, un máximo de [plazo, por ejemplo 12 meses], salvo que se inicie una relación comercial.
    - <strong>Copia técnica del envío en la web:</strong> 14 días.
    - <strong>Registros de seguridad del servidor:</strong> [plazo configurado en el servidor, por ejemplo 14 días].
    - <strong>Estadísticas:</strong> el código diario, un día como máximo; los totales, que no identifican a nadie, 24 meses.
    - <strong>Registro de actividad del panel de administración</strong> (solo usuarios de la web): 90 días.
    - <strong>Copias de seguridad:</strong> [plazo de las copias].

    Cuando una ley obligue a conservarlos más tiempo, los datos quedarán bloqueados durante ese plazo.

    ## 4. Quién puede acceder a los datos

    No vendemos ni cedemos tus datos a terceros, salvo obligación legal. Acceden a ellos los proveedores que nos prestan servicio, con un contrato de encargo de tratamiento:

    - <strong>Alojamiento de la web:</strong> [proveedor y país]
    - <strong>Correo electrónico:</strong> [proveedor y país]
    - <strong>Mantenimiento de la web:</strong> [proveedor, o eliminar si no accede a datos]

    [Confirmar: no se realizan transferencias de datos fuera del Espacio Económico Europeo. Si algún proveedor está fuera, indicar el país y la garantía aplicable.]

    ## 5. Tus derechos

    Puedes pedirnos acceder a tus datos, rectificarlos, suprimirlos, limitar su tratamiento, oponerte a él o recibirlos en un formato portable. También puedes retirar tu consentimiento en cualquier momento, sin que eso afecte a lo tratado antes.

    Escríbenos a [Correo] indicando qué derecho quieres ejercer. Si tenemos dudas razonables sobre tu identidad, te pediremos la información necesaria para confirmarla. Responderemos en el plazo de un mes.

    Si crees que no hemos atendido bien tu solicitud, puedes reclamar ante la Agencia Española de Protección de Datos (<a href="https://www.aepd.es">www.aepd.es</a>).

    ## 6. Cookies

    __COOKIES__Esta web no utiliza cookies de análisis ni de publicidad (las estadísticas de visitas funcionan sin cookies), ni contenidos de terceros que las instalen. Solo se usan cookies técnicas, necesarias para iniciar sesión, en los equipos de las personas que administran la web. Por eso no se muestra un aviso de cookies. Si esto cambia, actualizaremos esta política y pediremos tu consentimiento cuando sea necesario.

    ## 7. Cambios en esta política

    Podemos actualizar esta política si cambian la web o la normativa. La fecha de la última versión aparece al final.

    Última actualización: [fecha de publicación].
    TXT;

$replace = [
    '__TITULO__' => esc_html($cfg['title']),
    '__OBJETO__' => $shop
        ? '[Tienda: enlazar las condiciones de venta, con precios, envíos, desistimiento y garantías.]'
        : 'Desde la web no se contratan servicios ni se realizan pagos.',
    "__PEDIDOS__\n\n" => $shop
        ? "<strong>Pedidos.</strong> [Tienda: datos del pedido y de la cuenta, pago, envío, facturación y plazos legales de conservación.]\n\n"
        : '',
    '__COOKIES__' => $shop ? '[Tienda: añadir las cookies técnicas del carrito y de la sesión.] ' : '',
];
$aviso = strtr($aviso, $replace);
$privacidad = strtr($privacidad, $replace);

/** Guarda el borrador sin pisar nada publicado o editado. */
$save = static function (int $id, string $title, string $slug, string $text): int {
    $post = $id ? get_post($id) : null;
    $hash = $post ? (string) get_post_meta($post->ID, '_foundry_hash', true) : '';
    if ($post && (in_array($post->post_status, ['publish', 'trash'], true) || ($hash && md5($post->post_content) !== $hash))) {
        WP_CLI::log("  {$title}: publicada o editada a mano, no se toca");

        return $post->ID;
    }
    $id = wp_insert_post(wp_slash([
        'ID' => $post->ID ?? 0, 'post_type' => 'page', 'post_status' => 'draft', 'post_title' => $title, 'post_name' => $slug,
        'post_content' => foundry_legal_blocks($text), 'comment_status' => 'closed',
    ]), true);
    if (is_wp_error($id)) {
        throw new RuntimeException($id->get_error_message());
    }
    update_post_meta($id, '_foundry_hash', md5(get_post($id)->post_content));
    WP_CLI::log("  {$title}: borrador");

    return $id;
};

$found = get_posts(['post_type' => 'page', 'name' => 'aviso-legal', 'post_status' => 'any', 'numberposts' => 1, 'fields' => 'ids']);
update_option('foundry_legal_notice', $save((int) (get_option('foundry_legal_notice') ?: ($found[0] ?? 0)), 'Aviso legal', 'aviso-legal', $aviso));
update_option('wp_page_for_privacy_policy', $save((int) get_option('wp_page_for_privacy_policy'), 'Política de privacidad', 'politica-de-privacidad', $privacidad));
