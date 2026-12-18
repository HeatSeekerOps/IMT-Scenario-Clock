=== IMT Scenario Clock ===
Contributors: heatseekerops
Tags: clock, timer, countdown, training, exercise
Requires at least: 6.0
Tested up to: 7.2
Requires PHP: 7.4
Stable tag: 1.2.1
License: Apache-2.0
License URI: https://www.apache.org/licenses/LICENSE-2.0

Scenario clock, stopwatch and countdown timers for incident management team courses and exercises.

== Description ==

Puts the IMT Scenario Clock on any page: a big-screen scenario clock with time compression, a stopwatch,
countdown timers with warning and overtime states, scenario events, custom colours, and a JOIN QR code so
phones running the IMT Scenario Clock app (or other browsers) can follow the same clock.

* Shortcode: `[imt_scenario_clock]` (options: `height="900px"`, `link="no"`)
* Direct full-screen address: Settings → IMT Scenario Clock
* Time endpoint: `/wp-json/imt-clock/v1/time` (the web app corrects the browser clock against the server)

== Installation ==

1. Plugins → Add New → Upload Plugin → choose imt-scenario-clock-wordpress.zip → Install → Activate.
2. Add `[imt_scenario_clock]` to a page, or open the direct address from Settings → IMT Scenario Clock.
3. Serve the site over HTTPS so the JOIN camera scanner works.

== Frequently Asked Questions ==

= Do alarms sound when the phone is locked? =
Not in a browser. Use the IMT Scenario Clock phone app for alarms; the web clock shows warnings on screen.

= How accurate is the time? =
The web clock corrects the browser's clock against this server. Keep the server synchronised with NTP.

= Where do I get help? =
Email support@droppointone.com.

== Changelog ==

= 1.2.1 =
* After an update the clock reloads itself once to show the new version, so a hard refresh (Ctrl+Shift+R) is no longer needed.

= 1.2.0 =
* Paste agenda: Setup > Scenario events > Paste agenda... turns a copied agenda (DATE | TIME | ITEM | WHO, or a table from Word or Excel) into scenario events, with a preview first. Template: app/agenda-template.txt.
* NOW button: sets the scenario clock to the current time and runs it at real time.
* New Year's Eve default scenario.
* The app's address includes this version, so browsers load the new app instead of a cached one.

= 1.1.1 =
* Support contact: support@droppointone.com (also in the app's Setup > About).
* Loading screen shows progress, and the reason if the clock can't start.

= 1.1.0 =
* Join QR code now has a proper white border so phones can scan it.
* Join QR code is now a web link: any phone can join by scanning it with its own camera app (Setup > Join link).

= 1.0.0 =
* First release.
