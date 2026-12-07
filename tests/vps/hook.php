<?php

// Receptor de webhooks de prueba: guarda cada cuerpo recibido en una línea.
file_put_contents('/var/log/hook.log', file_get_contents('php://input') . "\n", FILE_APPEND);
