<?php
/**
 * Plugin Name:       IMT Scenario Clock
 * Plugin URI:        https://github.com/HeatSeekerOps/IMT-Scenario-Clock
 * Description:       Scenario clock, stopwatch and countdown timers for incident management team courses and exercises. Add it to a page with the shortcode [imt_scenario_clock].
 * Version:           1.2.1
 * Requires at least: 6.0
 * Requires PHP:      7.4
 * Author:            HeatSeekerOps
 * License:           Apache-2.0
 * License URI:       https://www.apache.org/licenses/LICENSE-2.0
 * Text Domain:       imt-scenario-clock
 */

if (!defined('ABSPATH')) {
    exit;
}

define('IMTSC_VERSION', '1.2.1');

/**
 * Time endpoint used by the web app to correct the browser clock:
 * GET /wp-json/imt-clock/v1/time  ->  {"ms": <server time in ms since 1970 UTC>}
 * Keep the web server's clock disciplined by NTP (e.g. chrony with
 * tick.usno.navy.mil / tock.usno.navy.mil) for a USNO-traceable clock.
 */
add_action('rest_api_init', function () {
    register_rest_route('imt-clock/v1', '/time', array(
        'methods'             => 'GET',
        'permission_callback' => '__return_true',
        'callback'            => function () {
            $response = new WP_REST_Response(array('ms' => (int) round(microtime(true) * 1000)));
            $response->header('Cache-Control', 'no-store, no-cache, must-revalidate, max-age=0');
            $response->header('Pragma', 'no-cache');
            return $response;
        },
    ));
});

/**
 * Address of the bundled web app, with the time endpoint passed along.
 */
function imtsc_app_url() {
    $app = plugins_url('app/index.html', __FILE__);
    $app = add_query_arg('v', IMTSC_VERSION, $app);
    return add_query_arg('time', rawurlencode(rest_url('imt-clock/v1/time')), $app);
}

/**
 * [imt_scenario_clock height="85vh" link="yes"]
 * height: CSS height of the embedded clock (default 85vh)
 * link:   show an "Open full screen" link under it (yes/no)
 */
add_shortcode('imt_scenario_clock', function ($atts) {
    $a = shortcode_atts(array('height' => '85vh', 'link' => 'yes'), $atts, 'imt_scenario_clock');
    $height = preg_match('/^\d+(\.\d+)?(px|vh|em|rem|%)$/', $a['height']) ? $a['height'] : '85vh';
    $src = imtsc_app_url();

    $html  = '<div class="imtsc-wrap" style="width:100%;">';
    $html .= '<iframe class="imtsc-frame" src="' . esc_url($src) . '"'
          . ' style="width:100%;height:' . esc_attr($height) . ';border:0;display:block;background:#0A1628;"'
          . ' allow="camera; fullscreen; screen-wake-lock" allowfullscreen loading="eager"'
          . ' title="' . esc_attr__('IMT Scenario Clock', 'imt-scenario-clock') . '"></iframe>';
    if (strtolower($a['link']) !== 'no') {
        $html .= '<p class="imtsc-open" style="margin:.5em 0 0;font-size:.9em;"><a href="' . esc_url($src)
              . '" target="_blank" rel="noopener">' . esc_html__('Open the scenario clock full screen', 'imt-scenario-clock')
              . '</a></p>';
    }
    $html .= '</div>';
    return $html;
});

/**
 * Settings → IMT Scenario Clock: how to use it, and the direct address.
 */
add_action('admin_menu', function () {
    add_options_page(
        __('IMT Scenario Clock', 'imt-scenario-clock'),
        __('IMT Scenario Clock', 'imt-scenario-clock'),
        'manage_options',
        'imt-scenario-clock',
        'imtsc_admin_page'
    );
});

function imtsc_admin_page() {
    $src = imtsc_app_url();
    echo '<div class="wrap"><h1>' . esc_html__('IMT Scenario Clock', 'imt-scenario-clock') . '</h1>';
    echo '<p>' . esc_html__('Add the clock to any page or post with this shortcode:', 'imt-scenario-clock') . '</p>';
    echo '<p><code>[imt_scenario_clock]</code> &nbsp; ' . esc_html__('or', 'imt-scenario-clock') . ' &nbsp; <code>[imt_scenario_clock height="900px" link="no"]</code></p>';
    echo '<p>' . esc_html__('Direct address (good for a projector, kiosk or bookmark):', 'imt-scenario-clock') . '<br><a href="' . esc_url($src) . '" target="_blank" rel="noopener">' . esc_html($src) . '</a></p>';
    echo '<h2>' . esc_html__('Notes', 'imt-scenario-clock') . '</h2><ul style="list-style:disc;margin-left:2em;">';
    echo '<li>' . esc_html__('The site must use HTTPS for the JOIN camera scanner to work.', 'imt-scenario-clock') . '</li>';
    echo '<li>' . esc_html__('The web clock checks its time against this server. Keep the server clock synchronised with NTP (the US Naval Observatory servers tick.usno.navy.mil and tock.usno.navy.mil can be used).', 'imt-scenario-clock') . '</li>';
    echo '<li>' . esc_html__('Alarms that sound with a phone locked need the IMT Scenario Clock phone app; in a browser, warnings show on screen while the page is open.', 'imt-scenario-clock') . '</li>';
    echo '<li>' . esc_html__('Phones running the app can follow this clock by scanning its JOIN QR code, and vice versa.', 'imt-scenario-clock') . '</li>';
    echo '</ul>';
    printf('<p>%s <code>%s</code></p>', esc_html__('Time endpoint:', 'imt-scenario-clock'), esc_html(rest_url('imt-clock/v1/time')));
    echo '</div>';
}

/** "Settings" link on the Plugins screen. */
add_filter('plugin_action_links_' . plugin_basename(__FILE__), function ($links) {
    array_unshift($links, '<a href="' . esc_url(admin_url('options-general.php?page=imt-scenario-clock')) . '">'
        . esc_html__('Settings', 'imt-scenario-clock') . '</a>');
    return $links;
});
