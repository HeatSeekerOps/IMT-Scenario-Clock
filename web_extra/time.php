<?php
// Time endpoint for the IMT Scenario Clock web app (optional).
// Upload beside index.html on a PHP-capable server; the web clock then
// corrects the browser clock against this server. Keep the server's clock
// synchronised with NTP.
header('Content-Type: application/json');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');
echo json_encode(array('ms' => (int) round(microtime(true) * 1000)));
