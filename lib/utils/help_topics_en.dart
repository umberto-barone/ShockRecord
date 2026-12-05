/*
  * SCOPO: Definizione dei testi di aiuto e documentazione dell'applicazione (in inglese).
  * COSA FA: Struttura i contenuti della guida in sezioni, argomenti (topics) e intervalli di valori (ranges).
  *         Fornisce testi brevi per i popup contestuali e descrizioni dettagliate per la guida completa.
  * COLLEGATO A: Utilizzato dai widget di aiuto in AnalysisScreen e dalla schermata dedicata alla documentazione.
  */

// Testi di help dell'app (inglese).
// - shortText  -> testo del pop-up con l'icona "i" accanto a ogni grafico/metrica
// - bullets / ranges / seeAlso -> guida completa
// Convenzione: availability = quickPopupAndGuide solo per gli argomenti
// collegati a un'icona "i" in app; gli altri compaiono solo nella guida.

enum HelpAvailability {
  fullGuideOnly,
  quickPopupAndGuide,
}

class HelpRangeText {
  final String label;
  final String range;
  final String meaning;

  const HelpRangeText({
    required this.label,
    required this.range,
    required this.meaning,
  });
}

class HelpTopicText {
  final String id;
  final String title;
  final String shortText;
  final List<String> bullets;
  final List<HelpRangeText> ranges;
  final List<String> seeAlso;
  final HelpAvailability availability;

  const HelpTopicText({
    required this.id,
    required this.title,
    required this.shortText,
    required this.bullets,
    this.ranges = const [],
    required this.seeAlso,
    this.availability = HelpAvailability.fullGuideOnly,
  });
}

class HelpSection {
  final String id;
  final String title;
  final List<String> topicIds;

  const HelpSection({
    required this.id,
    required this.title,
    required this.topicIds,
  });
}

const List<HelpSection> helpSections = [
  HelpSection(
    id: 'navigation',
    title: 'Navigation and app basics',
    topicIds: [
      'navigation.dynamic_side_menu',
      'getting_started.app_overview',
      'getting_started.typical_workflow',
      'getting_started.device_installation',
      'settings.app_settings',
    ],
  ),
  HelpSection(
    id: 'manager_files_connections',
    title: 'Manager, files and connections',
    topicIds: [
      'manager.overview',
      'file_management.phone_and_onboard_device',
      'connections.ble_connection',
      'connections.wifi_transfer',
      'connections.common_connection_problems',
    ],
  ),
  HelpSection(
    id: 'bike_setup_calibration',
    title: 'Bike setup and calibration',
    topicIds: [
      'bike_setup.overview',
      'bike_setup.suspension_settings',
      'calibration.sag_overview',
    ],
  ),
  HelpSection(
    id: 'analysis',
    title: 'Analysis',
    topicIds: [
      'analysis.overview',
      'analysis.quick_insight',
      'analysis.summary_screen',
      'analysis.travel_screen',
      'analysis.speed_screen',
      'analysis.damping_screen',
      'analysis.extra_screen',
      'analysis.travel_usage',
      'analysis.bottom_out_behavior',
      'analysis.compression_behavior',
      'analysis.rebound_behavior',
      'analysis.impacts',
      'analysis.dynamic_balance',
      'analysis.session_interpretation',
      'analysis.warnings',
    ],
  ),
  HelpSection(
    id: 'analysis_charts',
    title: 'Charts',
    topicIds: [
      'chart.travel_velocity_time',
      'chart.travel_distribution',
      'chart.stroke_length',
      'chart.speed_distribution',
      'chart.speed_balance',
      'chart.damping',
      'chart.combined_time',
      'chart.balance_scatter',
      'chart.travel_cloud',
      'chart.speed_cloud',
    ],
  ),
  HelpSection(
    id: 'analysis_metrics',
    title: 'Metrics',
    topicIds: [
      'metric.dynamic_sag',
      'metric.max_travel',
      'metric.cr_ratio',
      'metric.speed_threshold',
      'metric.balance_time',
      'metric.bbi',
      'metric.pack_down',
      'metric.harshness',
      'metric.end_stroke',
    ],
  ),
  HelpSection(
    id: 'device',
    title: 'On-board device',
    topicIds: [
      'device.button_and_led',
      'device.error_reset',
    ],
  ),
];

const List<HelpTopicText> helpTopicTexts = [
  // ---------------------------------------------------------------------------
  // NAVIGATION AND APP BASICS
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'navigation.dynamic_side_menu',
    title: 'Dynamic Side Menu',
    shortText:
        'The side menu gives quick access to the main screens of the app and can change according to the current context.',
    bullets: [
      'Use the side menu to move quickly between the main sections of the app.',
      'Some entries can change depending on connection status, selected session, or available actions.',
      'Use this menu to access additional features beyond those found in the bottom bar or in the home page menu.',
    ],
    seeAlso: [
      'getting_started.app_overview',
      'settings.app_settings',
      'manager.overview',
      'calibration.sag_overview',
      'analysis.overview',
    ],
  ),
  HelpTopicText(
    id: 'getting_started.app_overview',
    title: 'App Overview',
    shortText:
        'This app records, transfers, stores, and analyzes MTB telemetry data. It can keep track of suspension settings and can be used to calibrate and control static sag.',
    bullets: [
      'Use the app connected to the on-board device to record data or calibrate the static sag.',
      'Use the app alone to review and analyze ride files after downloading them.',
      'Store various bike setup data, for different trails for example, and analyze telemetry data based on the loaded setup.',
    ],
    seeAlso: [
      'navigation.dynamic_side_menu',
      'getting_started.typical_workflow',
      'analysis.overview',
    ],
  ),
  HelpTopicText(
    id: 'getting_started.typical_workflow',
    title: 'Typical Workflow',
    shortText:
        'A typical session starts with setup and Bluetooth connection, then recording, download, and analysis of the data.',
    bullets: [
      'Install sensors and check live values.',
      'Load or update the bike setup and connect to the device to synchronize it.',
      'Record one or more sessions.',
      'Download a session and open the analysis screen to review data.',
      'Use the app to check sag and keep track of different setups.',
    ],
    seeAlso: [
      'getting_started.device_installation',
      'calibration.sag_overview',
      'bike_setup.overview',
      'bike_setup.suspension_settings',
      'connections.ble_connection',
      'analysis.overview',
    ],
  ),
  HelpTopicText(
    id: 'getting_started.device_installation',
    title: 'Installing on the Bike',
    shortText:
        'Install sensors and the on-board device correctly before recording data.',
    bullets: [
      'Check mounting position and orientation.',
      'Keep the front sensor cable as parallel as possible to the fork axis and tighten the screws after securing the cable.',
      'Check that the brake or gear cables do not interfere with the front sensor or the sensor cable when rotating the handlebars.',
      'Maximum torque for the handlebar bracket screw is 3 Nm.',
      'For both sensors, make sure maximum suspension travel is lower than free sensor travel.',
      'For the rear sensor, mount the fixed part to a fixed part of the frame.',
      'Make sure all parts stay stable during vibration and impacts.',
      'Protect cables and connectors.',
      'Verify live values before starting a session.',
    ],
    seeAlso: [
      'connections.ble_connection',
      'bike_setup.suspension_settings',
      'calibration.sag_overview',
    ],
  ),
  HelpTopicText(
    id: 'settings.app_settings',
    title: 'App Settings',
    shortText:
        'This screen controls how data is displayed and interpreted in the app.',
    bullets: [
      'Use this screen to adjust analysis and display options.',
      'Some settings affect graph appearance, thresholds, filters, or smoothing.',
      'Examples: the speed threshold that separates low and high speed, the bottom-out threshold, the minimum stroke length and duration, the histogram bucket size and the balance time tolerance.',
      'Review these settings before comparing sessions: the same session can give different numbers with different settings.',
    ],
    seeAlso: [
      'metric.speed_threshold',
      'metric.balance_time',
      'analysis.overview',
      'analysis.session_interpretation',
    ],
  ),

  // ---------------------------------------------------------------------------
  // MANAGER, FILES AND CONNECTIONS
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'manager.overview',
    title: 'Device Manager',
    shortText:
        'This screen is used to browse, manage and download recorded sessions.',
    bullets: [
      'Use this screen to access sessions stored on the on-board device.',
      'To make this screen available, you need to connect to the device via Bluetooth.',
      'When this screen is active, the following additional commands are available in the side menu: System Info, Log, Clear all SD, Reset Ride Counter.',
    ],
    seeAlso: [
      'file_management.phone_and_onboard_device',
      'connections.wifi_transfer',
      'connections.ble_connection',
    ],
  ),
  HelpTopicText(
    id: 'file_management.phone_and_onboard_device',
    title: 'Storing Rides',
    shortText:
        'Records are stored on the on-board device. Downloaded files are stored on the phone.',
    bullets: [
      'On-board device files must be downloaded to the phone before analysis.',
      'Phone files are ready for local use and do not require a device connection.',
      'Available actions depend on file location.',
    ],
    seeAlso: [
      'manager.overview',
      'connections.wifi_transfer',
      'connections.common_connection_problems',
      'analysis.overview',
    ],
  ),
  HelpTopicText(
    id: 'connections.ble_connection',
    title: 'Bluetooth Connection',
    shortText: 'Bluetooth is used to connect the app to the on-board device.',
    bullets: [
      'Grant all required permissions before connecting.',
      'Use Bluetooth for device discovery and live communication.',
      'Stay close to the bike during pairing and checks.',
    ],
    seeAlso: [
      'getting_started.device_installation',
      'connections.common_connection_problems',
      'manager.overview',
    ],
  ),
  HelpTopicText(
    id: 'connections.wifi_transfer',
    title: 'Ride Download',
    shortText:
        'The app downloads ride files from the device using a local Wi-Fi network. Use Wi-Fi transfer to download files from the on-board device to the phone.',
    bullets: [
      'Keep the transfer screen open until the download ends.',
      'The device LED uses a medium blink pattern while the Wi-Fi download is active.',
    ],
    seeAlso: [
      'manager.overview',
      'file_management.phone_and_onboard_device',
      'connections.common_connection_problems',
      'device.button_and_led',
      'analysis.overview',
    ],
  ),
  HelpTopicText(
    id: 'connections.common_connection_problems',
    title: 'Connection problems',
    shortText:
        'This topic explains common Bluetooth and Wi-Fi connection issues.',
    bullets: [
      'Check power, distance, and device status first.',
      'Reset the device if the Bluetooth connection does not work and try again.',
      'Make sure the battery is charged enough if the Wi-Fi connection fails.',
      'Device error codes:',
      'ERR 1 means front encoder error.',
      'ERR 2 means SD card initialization error.',
      'ERR 8 means rear encoder error.',
      'ERR 16 means front encoder magnet error.',
    ],
    seeAlso: [
      'connections.ble_connection',
      'connections.wifi_transfer',
      'file_management.phone_and_onboard_device',
      'manager.overview',
      'device.error_reset',
    ],
  ),

  // ---------------------------------------------------------------------------
  // BIKE SETUP AND CALIBRATION
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'bike_setup.overview',
    title: 'Bike setup screen',
    shortText:
        'This screen is used to create, load, and manage the bike configuration; if synchronized with the device, the current configuration will be recorded in the telemetry data and used for analysis.',
    bullets: [
      'Use this screen to store suspension settings and setup notes.',
      'Different setups can be saved for different trails or conditions.',
      'Correct setup data helps you interpret telemetry more reliably.',
    ],
    seeAlso: [
      'bike_setup.suspension_settings',
      'analysis.overview',
      'calibration.sag_overview',
    ],
  ),
  HelpTopicText(
    id: 'bike_setup.suspension_settings',
    title: 'Suspension settings',
    shortText:
        'Store the suspension setup used for the session to read telemetry in the right context.',
    bullets: [
      'This screen can also be used to track setup changes over time or to store different setups for different trails.',
      'Fork travel, shock stroke and rear wheel travel are required: the app uses them to convert sensor readings into wheel travel and speed.',
      'The rear suspension leverage ratio is calculated automatically as wheel travel divided by shock stroke. For better results, enter the leverage ratio at 0%, 30%, and 100% of shock stroke. In that case, the calculated value is not used.',
      'Update the setup after each change and record runs with the correct setup loaded.',
      'Use setup data together with travel and damping analysis.',
    ],
    seeAlso: [
      'bike_setup.overview',
      'analysis.travel_usage',
      'analysis.compression_behavior',
      'analysis.bottom_out_behavior',
      'analysis.travel_screen',
      'analysis.damping_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'calibration.sag_overview',
    title: 'Calibration and Sag',
    shortText:
        'This screen is used to calibrate the system and check suspension sag.',
    bullets: [
      'Use this screen before recording if calibration is required.',
      'Use it to check front and rear sag values.',
      'Repeat calibration after sensor changes or major setup changes.',
      'Use consistent bike position and setup during sag checks.',
      'Static sag (measured here, standing on the bike) is different from dynamic sag (average position while riding).',
    ],
    seeAlso: [
      'getting_started.typical_workflow',
      'bike_setup.suspension_settings',
      'metric.dynamic_sag',
      'analysis.travel_usage',
      'analysis.summary_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),

  // ---------------------------------------------------------------------------
  // ANALYSIS - SCREENS
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'analysis.overview',
    title: 'Analysis overview',
    shortText:
        'The analysis screen helps you read travel usage, damping, impacts, and setup behavior.',
    bullets: [
      'Use this screen to review the recorded session.',
      'Select the channel to analyze: Fork, Rear (shock, expressed at the wheel) or Combined (front and rear compared).',
      'Read each section in relation to terrain and bike setup.',
      'Do not judge a setup from one value alone.',
    ],
    seeAlso: [
      'analysis.quick_insight',
      'analysis.summary_screen',
      'analysis.travel_screen',
      'analysis.speed_screen',
      'analysis.damping_screen',
      'analysis.extra_screen',
      'bike_setup.suspension_settings',
    ],
  ),
  HelpTopicText(
    id: 'analysis.quick_insight',
    title: 'Quick Insight',
    shortText:
        'Quick Insight summarizes the main metrics and warnings of all channels in a single view.',
    bullets: [
      'Use it as the first look at a session, before opening the detailed charts.',
      'It collects the key values of fork, rear and combined analysis and the warnings raised on the data.',
      'Read the suggestions as hints to verify with the charts and with how the bike felt, not as automatic setup changes.',
    ],
    seeAlso: [
      'analysis.summary_screen',
      'analysis.warnings',
      'analysis.session_interpretation',
    ],
  ),
  HelpTopicText(
    id: 'analysis.summary_screen',
    title: 'Summary screen',
    shortText:
        'This sub-screen gives a general overview of the loaded session and the main values to inspect first.',
    bullets: [
      'Use this section as the starting point before reading detailed charts.',
      'It helps identify the overall behavior of the session and highlights the main values worth checking.',
      'Use it together with the loaded bike setup to interpret the run correctly.',
      'On top of the graph there are some metrics that summarize the behavior of the selected suspension.',
      'Examples include bottom out, dynamic sag, max travel, and compression/rebound ratio.',
    ],
    seeAlso: [
      'chart.travel_velocity_time',
      'metric.dynamic_sag',
      'metric.max_travel',
      'metric.cr_ratio',
      'analysis.bottom_out_behavior',
      'analysis.session_interpretation',
    ],
  ),
  HelpTopicText(
    id: 'analysis.travel_screen',
    title: 'Travel screen',
    shortText:
        'This sub-screen collects the charts and metrics related to suspension travel usage.',
    bullets: [
      'Use this section to inspect stroke usage during the run.',
      'Travel-related charts help identify support, deep travel use, and bottom-out tendency.',
      'Read this section together with the bike setup and sag values.',
      'Travel usage is divided into four main zones: Extension, Sag, Active and Deep.',
    ],
    seeAlso: [
      'chart.travel_distribution',
      'chart.stroke_length',
      'analysis.travel_usage',
      'analysis.bottom_out_behavior',
      'calibration.sag_overview',
    ],
  ),
  HelpTopicText(
    id: 'analysis.speed_screen',
    title: 'Speed screen',
    shortText:
        'This sub-screen collects the charts and metrics related to suspension speed.',
    bullets: [
      'Use this section to inspect how quickly the suspension moves in compression and rebound.',
      'Speed-related charts help distinguish smooth loading from sharp impacts.',
      'Read this section together with travel and damping information.',
    ],
    seeAlso: [
      'chart.speed_distribution',
      'chart.speed_balance',
      'metric.cr_ratio',
      'analysis.compression_behavior',
      'analysis.rebound_behavior',
      'analysis.impacts',
    ],
  ),
  HelpTopicText(
    id: 'analysis.damping_screen',
    title: 'Damping screen',
    shortText:
        'This sub-screen collects the charts and metrics related to damping behavior.',
    bullets: [
      'Use this section to understand support, control, and suspension response.',
      'Damping-related information should be interpreted together with setup changes.',
      'Read this section together with speed and travel data.',
    ],
    seeAlso: [
      'chart.damping',
      'analysis.compression_behavior',
      'analysis.rebound_behavior',
      'bike_setup.suspension_settings',
      'analysis.speed_screen',
    ],
  ),
  HelpTopicText(
    id: 'analysis.extra_screen',
    title: 'Extra screen',
    shortText:
        'This sub-screen collects additional charts and metrics that complete the analysis of the session.',
    bullets: [
      'Use this section for complementary information that does not fit only in summary, travel, speed, or damping sections.',
      'It includes metrics such as pack-down, harshness and end-stroke exposure, and the front/rear clouds.',
      'Read this section after the main sub-screens to complete the interpretation.',
    ],
    seeAlso: [
      'metric.pack_down',
      'metric.harshness',
      'metric.end_stroke',
      'chart.travel_cloud',
      'chart.speed_cloud',
      'analysis.session_interpretation',
    ],
  ),

  // ---------------------------------------------------------------------------
  // ANALYSIS - GENERAL TOPICS
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'analysis.travel_usage',
    title: 'Travel usage',
    shortText:
        'Travel usage shows how much of the suspension stroke is used during a ride.',
    bullets: [
      'The stroke is divided into four zones: Extension, Sag, Active and Deep.',
      'Most of the time should be spent in the Sag and Active zones; a healthy ride keeps Sag plus Active at about 80% or more.',
      'Very little time in Active can indicate a setup that is too firm or too soft at the start of the stroke, or a smooth trail.',
      'Frequent time in Deep or at the end of the stroke can indicate heavy impacts or low support.',
      'Read travel data together with terrain, riding style, and setup.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Extension',
        range: '0-15%',
        meaning: 'Suspension close to fully extended: topping out or unloaded.',
      ),
      HelpRangeText(
        label: 'Sag',
        range: '15-35%',
        meaning: 'Normal riding position, where the suspension rests while riding.',
      ),
      HelpRangeText(
        label: 'Active',
        range: '35-85%',
        meaning: 'Main working zone for bumps and support.',
      ),
      HelpRangeText(
        label: 'Deep',
        range: '85-100%',
        meaning: 'Heavy compressions, close to bottom-out.',
      ),
    ],
    seeAlso: [
      'chart.travel_distribution',
      'analysis.travel_screen',
      'analysis.bottom_out_behavior',
      'metric.dynamic_sag',
      'metric.max_travel',
      'bike_setup.suspension_settings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.bottom_out_behavior',
    title: 'Bottom-out behavior',
    shortText:
        'Bottom-out behavior shows how often the suspension reaches the end of its stroke. The value is shown as Z / K: bottom-outs / full bottom-outs.',
    bullets: [
      'Z counts the events above the bottom-out threshold (95% of travel by default, configurable); K counts only the events that reached about 99% of travel.',
      'Two entries closer than 80 ms are merged into a single event.',
      'Occasional bottom-out can be normal on hard hits.',
      'Frequent bottom-out can indicate low support or high impact severity.',
      'Read this topic together with travel usage and max travel.',
    ],
    ranges: [
      HelpRangeText(
        label: 'None',
        range: '0 events',
        meaning: 'No bottom-out detected.',
      ),
      HelpRangeText(
        label: 'Occasional',
        range: '1-2 events',
        meaning: 'Can be acceptable depending on terrain.',
      ),
      HelpRangeText(
        label: 'Frequent',
        range: '3+ events',
        meaning: 'May indicate low end-stroke support.',
      ),
    ],
    seeAlso: [
      'analysis.travel_usage',
      'analysis.travel_screen',
      'metric.max_travel',
      'metric.end_stroke',
      'analysis.session_interpretation',
      'bike_setup.suspension_settings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.compression_behavior',
    title: 'Compression speed',
    shortText:
        'Compression speed describes how quickly the suspension moves into its travel.',
    bullets: [
      'Low compression speed is typical of smoother loading.',
      'High compression speed is linked to sharper impacts and faster riding.',
      'Speeds are the peak speed of each compression stroke, in mm/s. Values depend heavily on trail and rider speed.',
      'As an indication, fast riding on rough terrain reaches compression peaks of several thousand mm/s; peaks that stay very low on rough terrain can mean too much compression damping.',
      'Use this section to understand support and impact response.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Slow',
        range: 'Low range',
        meaning: 'Smooth loading and gradual compression.',
      ),
      HelpRangeText(
        label: 'Medium',
        range: 'Mid range',
        meaning: 'Normal support during active riding.',
      ),
      HelpRangeText(
        label: 'Fast',
        range: 'High range',
        meaning: 'Sharp impacts or aggressive loading.',
      ),
    ],
    seeAlso: [
      'chart.speed_distribution',
      'metric.speed_threshold',
      'analysis.speed_screen',
      'analysis.impacts',
      'analysis.rebound_behavior',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.rebound_behavior',
    title: 'Rebound speed',
    shortText:
        'Rebound speed describes how quickly the suspension returns after compression.',
    bullets: [
      'Slow rebound can reduce return speed and recovery: the bike feels dead, packs down and sits lower in the travel.',
      'Fast rebound can make the bike feel lively or unstable: the suspension kicks back, feels harsh and can lose traction.',
      'Speeds are the peak speed of each rebound stroke, in mm/s. Faster riding and rougher terrain need faster rebound.',
      'Read this topic together with compression behavior and setup.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Slow return',
        range: 'Low range',
        meaning: 'Controlled but slower recovery.',
      ),
      HelpRangeText(
        label: 'Balanced return',
        range: 'Mid range',
        meaning: 'Controlled recovery for general riding.',
      ),
      HelpRangeText(
        label: 'Fast return',
        range: 'High range',
        meaning: 'Quick recovery with less damping control.',
      ),
    ],
    seeAlso: [
      'chart.speed_distribution',
      'chart.speed_balance',
      'metric.pack_down',
      'analysis.speed_screen',
      'analysis.compression_behavior',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.impacts',
    title: 'Impacts',
    shortText:
        'Impacts highlight sharp load events and harsher sections of the ride.',
    bullets: [
      'Higher peaks usually indicate stronger hits.',
      'Repeated harsh events can point to rough terrain or aggressive riding.',
      'Read impact data together with travel and compression behavior.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Low impact',
        range: 'Low range',
        meaning: 'Small hits and trail chatter.',
      ),
      HelpRangeText(
        label: 'Medium impact',
        range: 'Mid range',
        meaning: 'Moderate impacts during normal riding.',
      ),
      HelpRangeText(
        label: 'High impact',
        range: 'High range',
        meaning: 'Strong hits, landings, or harsh events.',
      ),
    ],
    seeAlso: [
      'analysis.speed_screen',
      'analysis.compression_behavior',
      'analysis.bottom_out_behavior',
      'metric.harshness',
      'analysis.extra_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.dynamic_balance',
    title: 'Dynamic Balance',
    shortText:
        'Dynamic Balance evaluates how well the front and rear suspension work together: for the same stroke length, do they move at a similar speed?',
    bullets: [
      'For each stroke the app measures its length and its peak speed, both as a percentage of the travel of that end, so fork and rear can be compared even with different travel.',
      'A trend line is calculated for the front and one for the rear, separately for compression and rebound. The closer the two lines, the better the balance.',
      'The score is 100% when the two lines coincide and decreases as the ratio between the rear and front slopes moves away from 1.',
      'The "Balance Time Tolerance" setting in App Settings defines how close the front and rear speeds must be to count as balanced time (default 20%).',
      'A lower tolerance requires tighter agreement, a higher tolerance (up to 50%) is more forgiving and better for very technical or irregular terrain.',
      'Low regression quality (R2) warnings indicate that the terrain or riding style did not provide enough consistent strokes for a reliable score.',
      'A balanced bike is not necessarily a well tuned bike: balance can be intentionally different, for example on very steep tracks.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Balanced',
        range: '90-100%',
        meaning: 'Front and rear respond to the terrain in a very similar way.',
      ),
      HelpRangeText(
        label: 'Minor Imbalance',
        range: '75-90%',
        meaning: 'Slight differences between front and rear response.',
      ),
      HelpRangeText(
        label: 'Significant Imbalance',
        range: '<75%',
        meaning: 'Front and rear are reacting differently to the terrain.',
      ),
    ],
    seeAlso: [
      'chart.balance_scatter',
      'metric.balance_time',
      'metric.bbi',
      'analysis.overview',
      'settings.app_settings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'analysis.session_interpretation',
    title: 'Session interpretation',
    shortText:
        'Session interpretation combines the main analysis sections to help you read the full ride.',
    bullets: [
      'Compare travel, damping, impacts, and setup together.',
      'Use trends, not one value alone.',
      'Change one thing at a time and compare sessions recorded on the same trail and at a similar pace.',
      'Interpret data in the context of terrain and riding style: a smooth trail will always use less travel.',
      'Trim pauses and slow sections from the recording before judging the setup.',
    ],
    seeAlso: [
      'analysis.quick_insight',
      'analysis.summary_screen',
      'analysis.travel_usage',
      'analysis.bottom_out_behavior',
      'bike_setup.suspension_settings',
    ],
  ),
  HelpTopicText(
    id: 'analysis.warnings',
    title: 'Data warnings',
    shortText:
        'Warnings tell you when the recording or the setup may make some values unreliable.',
    bullets: [
      'Each warning starts with the channel it refers to (Fork, Shock or Combined) and is shown in the matching screen and in the matching section of Quick Insight.',
      'Check calibration: many readings fall outside the declared travel. Calibrate again and check the travel values in the bike setup.',
      'Pause in the recording: a long stop was detected. Consider trimming the session, so that sag and the other metrics refer to the actual ride.',
      'Dynamic sag differs from the plain position mean: usually caused by pauses or data dropouts.',
      'Travel mismatch: the wheel travel calculated from the leverage ratio differs from the declared wheel travel. Check the leverage ratio values.',
      'Speed balance low accuracy: the relation between compression and rebound speeds is weak, so the score is less reliable.',
      'Dropouts and discarded rows indicate missing or invalid samples in the file.',
    ],
    seeAlso: [
      'analysis.quick_insight',
      'metric.dynamic_sag',
      'bike_setup.suspension_settings',
      'calibration.sag_overview',
    ],
  ),

  // ---------------------------------------------------------------------------
  // CHARTS (one entry per chart with an info icon)
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'chart.travel_velocity_time',
    title: 'Travel and velocity over time',
    shortText:
        'Shows the suspension position and speed along the whole ride. Use it to find where the big hits happen and to select the part of the ride you want to look at.',
    bullets: [
      'Position is shown from fully extended to fully compressed, in % or mm of travel.',
      'Speed is positive in compression and negative in rebound.',
      'Peaks that reach the top of the position scale are bottom-out events.',
      'Long flat parts at constant position are stops or very smooth sections: they can be trimmed away.',
      'The chart is simplified for drawing only; all calculations use the full recording.',
    ],
    seeAlso: [
      'analysis.summary_screen',
      'metric.dynamic_sag',
      'analysis.bottom_out_behavior',
      'analysis.warnings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.travel_distribution',
    title: 'Travel distribution',
    shortText:
        'Shows how much of the ride time the suspension spends at each position of its stroke. A healthy setup has a main peak around the sag and a gradual tail towards the end of the stroke.',
    bullets: [
      'Each bar is the share of time spent in that slice of the stroke. The slice size is set in App Settings. Long pauses are excluded: only the active part of the ride is counted.',
      'Colors and the summary above the chart group the time in Extension (0-15%), Sag (15-35%), Active (35-85%) and Deep (85-100%).',
      'Healthy shape: the peak is near the dynamic sag, Sag plus Active make up most of the time (about 80% or more) and the Active zone fades out gradually.',
      'Peak too close to the start of the stroke: too stiff or too much preload, or smooth terrain. Peak too deep: too soft or too little preload.',
      'A sharp cut at a stroke value can mean the suspension rarely uses the rest of its travel; a long tail towards 100% means frequent deep compressions.',
      'For the Rear channel the distribution refers to the shock stroke, while max travel refers to the wheel.',
      'Always read it together with max travel, bottom-out and the type of trail.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Extension',
        range: '0-15%',
        meaning: 'Almost fully extended.',
      ),
      HelpRangeText(
        label: 'Sag',
        range: '15-35%',
        meaning: 'Normal riding position.',
      ),
      HelpRangeText(
        label: 'Active',
        range: '35-85%',
        meaning: 'Working zone for bumps.',
      ),
      HelpRangeText(
        label: 'Deep',
        range: '85-100%',
        meaning: 'Heavy hits and bottom-out.',
      ),
    ],
    seeAlso: [
      'analysis.travel_usage',
      'metric.dynamic_sag',
      'metric.max_travel',
      'analysis.bottom_out_behavior',
      'chart.stroke_length',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.stroke_length',
    title: 'Stroke length distribution',
    shortText:
        'Shows how long the compression and rebound strokes are, as a percentage of travel. It tells whether the ride is made of small bumps or of large hits.',
    bullets: [
      'Each stroke is one compression or one rebound movement; strokes that are too short or too fast are ignored (see minimum travel and time in App Settings).',
      'Many short strokes mean trail chatter and small bumps; long strokes mean big hits, drops or jumps.',
      'Compression and rebound shapes should look similar: a clear difference between them can mean the suspension does not fully return between hits.',
      'Strokes close to 100% are full-travel events.',
      'For the Rear channel lengths are in % of the shock stroke.',
      'This chart describes the terrain and the riding as much as the setup: do not change the setup from this chart alone.',
    ],
    seeAlso: [
      'chart.travel_distribution',
      'chart.speed_distribution',
      'metric.pack_down',
      'settings.app_settings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.speed_distribution',
    title: 'Speed distribution',
    shortText:
        'Shows how fast the suspension moves: the peak speed of each compression and rebound stroke, in mm/s. Compression and rebound use the same scale so they can be compared directly.',
    bullets: [
      'Most strokes are slow; only a few are very fast. The right end of the chart shows the fastest hits of the ride.',
      'Compare the position of the compression and rebound peaks and how wide each distribution is.',
      'A wide distribution means a large range of speeds: low-speed and high-speed damping can be adjusted separately.',
      'Speeds below the speed threshold are low speed (LS), above it high speed (HS).',
      'Faster riding and rougher terrain move the distribution to the right.',
      'For the Rear channel speeds are those of the wheel, not of the shock shaft.',
    ],
    seeAlso: [
      'analysis.compression_behavior',
      'analysis.rebound_behavior',
      'metric.speed_threshold',
      'metric.cr_ratio',
      'chart.speed_balance',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.speed_balance',
    title: 'Speed balance',
    shortText:
        'Compares how fast the suspension compresses with how fast it returns. Each dot is one compression followed by its rebound: the closer to the diagonal, the more rebound matches compression.',
    bullets: [
      'Horizontal axis: peak compression speed. Vertical axis: peak rebound speed of the following stroke.',
      'The diagonal means equal speeds. The green band around it is the target zone.',
      'The line is the trend of all dots, forced through the origin. Its slope is the rebound/compression speed ratio, with 1.0 as target.',
      'Dots above the diagonal: rebound faster than compression (bouncy, lively). Dots below: rebound slower than compression (suspension may pack down and feel dead).',
      'Low-speed and high-speed dots have different colors, so you can see which range is off: mostly high-speed dots off the diagonal point to high-speed rebound, otherwise to low-speed rebound.',
      'The score is 100% on the diagonal and decreases as the slope moves away from 1.0.',
      'At least 30 compression-rebound pairs are needed; a warning is shown when the relation between the two speeds is weak.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Balanced',
        range: '90-100%',
        meaning: 'Rebound follows compression closely.',
      ),
      HelpRangeText(
        label: 'Minor deviation',
        range: '75-90%',
        meaning: 'Slightly faster or slower rebound.',
      ),
      HelpRangeText(
        label: 'Large deviation',
        range: '<75%',
        meaning: 'Rebound clearly too fast or too slow.',
      ),
    ],
    seeAlso: [
      'analysis.rebound_behavior',
      'chart.speed_distribution',
      'metric.speed_threshold',
      'metric.pack_down',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.damping',
    title: 'Damping: velocity vs position',
    shortText:
        'Shows at which point of the stroke the suspension reaches its peak speed. Each dot is one stroke: position on the horizontal axis, speed on the vertical axis (compression up, rebound down).',
    bullets: [
      'Dots above the zero line are compressions, below are rebounds.',
      'The vertical line marks the dynamic sag.',
      'The dense areas show where the suspension works most. Dots around the sag mean smooth trails; many dots in the middle of the stroke mean aggressive riding; many dots in the deep zone mean a too soft setup or very rough terrain.',
      'The line is a robust trend of the compression dots and describes how the compression speed changes along the stroke.',
      'Isolated dots far from the others are single hard hits.',
      'This chart is informative: it is not scored and it does not give a setup recommendation on its own.',
      'For the Rear channel, speed and position are those of the wheel.',
    ],
    seeAlso: [
      'analysis.damping_screen',
      'metric.dynamic_sag',
      'chart.speed_distribution',
      'chart.travel_distribution',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.combined_time',
    title: 'Normalized travel vs time',
    shortText:
        'Draws fork and rear travel on the same time axis, each as a percentage of its own travel. It shows at a glance whether front and rear move together.',
    bullets: [
      'The two curves should rise and fall together on the same obstacle.',
      'The two horizontal lines are the dynamic sag of each end. Lines at similar heights mean a similar ride height front and rear.',
      'The balanced time shown above the chart is the share of the ride in which front and rear speeds are within the tolerance set in App Settings.',
      'A curve that is always higher than the other means that end works deeper in its travel.',
      'A big difference in dynamic sag changes the bike geometry: it can be intentional, but check it.',
    ],
    seeAlso: [
      'metric.dynamic_sag',
      'metric.balance_time',
      'metric.bbi',
      'analysis.dynamic_balance',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.balance_scatter',
    title: 'Compression / Rebound balance',
    shortText:
        'Compares fork and rear stroke by stroke. Each dot is one stroke: its length (% of travel) and its peak speed (% of travel per second). Fork and rear trend lines that overlap mean a balanced bike.',
    bullets: [
      'Switch between compression and rebound to see the two phases separately.',
      'Both axes are normalized to the travel of each end, so different fork and rear travel can be compared.',
      'If the rear line is steeper than the fork line, the rear moves faster than the fork for the same stroke length, and the other way round.',
      'The ratio between the two slopes (CSR for compression, RSR for rebound) is 1.0 when balanced.',
      'The score summarizes how far the ratio is from 1.0. A warning appears when the relation is weak or there are too few strokes.',
      'Use trails and sections that match the riding you want to optimize: flat or slow sections give unreliable results.',
    ],
    seeAlso: [
      'analysis.dynamic_balance',
      'metric.balance_time',
      'chart.speed_balance',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.travel_cloud',
    title: 'Travel cloud',
    shortText:
        'Shows fork and rear position at the same instant. Green dots: both ends moving in the same direction. Orange dots: ends moving in opposite directions.',
    bullets: [
      'Green means both ends are compressing or both are extending; orange means one is compressing while the other is extending.',
      'A cloud along the diagonal means front and rear use their travel in a similar way.',
      'Many orange dots show pitching motion between front and rear, typical of braking, pedaling or rider movements.',
      'Instants with both suspensions standing still are not plotted.',
    ],
    seeAlso: [
      'chart.speed_cloud',
      'chart.combined_time',
      'analysis.extra_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'chart.speed_cloud',
    title: 'Speed cloud',
    shortText:
        'Shows fork and rear speed at the same instant. Green dots: both ends moving in the same direction. Orange dots: ends moving in opposite directions.',
    bullets: [
      'Dots near the diagonal mean front and rear move at similar speeds.',
      'The top-right and bottom-left areas are green: both ends compressing or both extending.',
      'Orange dots in the other areas show opposite movement of the two ends.',
      'Instants with both suspensions standing still are not plotted.',
    ],
    seeAlso: [
      'chart.travel_cloud',
      'chart.balance_scatter',
      'analysis.extra_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),

  // ---------------------------------------------------------------------------
  // METRICS (one entry per metric with an info icon)
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'metric.dynamic_sag',
    title: 'Dynamic sag',
    shortText:
        'The average position of the suspension while riding, weighted by time. It shows how deep in its travel the suspension works on average.',
    bullets: [
      'It is different from static sag, which is measured standing still on the bike.',
      'Dynamic sag is usually higher than static sag because the suspension is loaded while riding.',
      'Only compare values from similar trails: on a smooth trail it is lower than on a rough one.',
      'Pauses in the recording distort the value: trim them or check the warnings.',
      'Typical values: fork about 10-30% of travel, shock about 20-35%.',
      'Front and rear should be coherent with each other; a large difference changes the bike geometry.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Fork',
        range: '10-30%',
        meaning: 'Typical dynamic sag zone for the fork.',
      ),
      HelpRangeText(
        label: 'Shock',
        range: '20-35%',
        meaning: 'Typical dynamic sag zone for the rear shock.',
      ),
    ],
    seeAlso: [
      'calibration.sag_overview',
      'chart.travel_distribution',
      'chart.combined_time',
      'metric.bbi',
      'analysis.warnings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.max_travel',
    title: 'Max travel',
    shortText:
        'The deepest point reached by the suspension during the ride, as mm and % of the available travel.',
    bullets: [
      'A good setup uses most of the travel on the hardest hits without hitting the end too often.',
      'Max travel well below the typical range on a demanding trail can mean the setup is too stiff or the progression is too strong.',
      'Max travel always close to 100% with bottom-outs can mean the setup is too soft or lacks end-stroke support.',
      'For the Rear channel the value is expressed at the wheel.',
      'It depends on the single deepest hit: read it together with travel distribution and bottom-out.',
    ],
    ranges: [
      HelpRangeText(
        label: 'Fork',
        range: '75-90%',
        meaning: 'Typical max travel for a well used fork.',
      ),
      HelpRangeText(
        label: 'Rear (wheel)',
        range: '80-90%',
        meaning: 'Typical max travel for a well used rear suspension.',
      ),
    ],
    seeAlso: [
      'chart.travel_distribution',
      'analysis.bottom_out_behavior',
      'analysis.travel_usage',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.cr_ratio',
    title: 'C/R ratio',
    shortText:
        'The ratio between the typical compression speed and the typical rebound speed. Around 1.0 means the suspension returns about as fast as it compresses.',
    bullets: [
      'It is calculated as the median of the compression peak speeds divided by the median of the rebound peak speeds.',
      'It is also shown separately for low-speed (LS) and high-speed (HS) strokes.',
      'Higher than 1: compression is faster than rebound. Lower than 1: rebound is faster than compression.',
      'It is a comparison between phases, not a goal by itself: a slow bike with a perfect C/R is still slow.',
      'Use the Speed balance chart to see which strokes are responsible for the deviation.',
    ],
    seeAlso: [
      'chart.speed_balance',
      'chart.speed_distribution',
      'metric.speed_threshold',
      'analysis.rebound_behavior',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.speed_threshold',
    title: 'Low / high speed threshold',
    shortText:
        'The speed that separates low-speed from high-speed movements. Strokes slower than the threshold are low speed (LS), faster ones are high speed (HS).',
    bullets: [
      'The default is 200 mm/s and it can be changed in App Settings.',
      'Low speed is typical of body movements, braking, pedaling and cornering; high speed of hits from rocks, roots and landings.',
      'Low-speed and high-speed values are compared separately because they are controlled by different damping adjusters.',
      'Changing the threshold changes the numbers shown, not the recorded data.',
    ],
    seeAlso: [
      'settings.app_settings',
      'metric.cr_ratio',
      'chart.speed_distribution',
      'chart.speed_balance',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.balance_time',
    title: 'Balanced time',
    shortText:
        'The share of the ride in which fork and rear move at a similar speed, within the tolerance set in App Settings.',
    bullets: [
      'Fork and rear speeds are compared as a percentage of their own travel.',
      'The tolerance (default 20%) defines how close the two speeds must be to count as balanced.',
      'The rest of the time is split between fork faster and rear faster.',
      'A low value does not always mean a problem: obstacles do not hit front and rear at the same time.',
      'Use it to compare sessions on the same trail rather than as an absolute target.',
    ],
    seeAlso: [
      'analysis.dynamic_balance',
      'chart.combined_time',
      'chart.balance_scatter',
      'settings.app_settings',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.bbi',
    title: 'Bike Balance Index (BBI)',
    shortText:
        'The difference between the dynamic sag of the fork and that of the rear, both as a percentage of their travel. It shows if the bike sits level or tilted forward or backward.',
    bullets: [
      'Close to zero: front and rear ride at a similar depth in their travel.',
      'Positive: the fork works deeper than the rear, the front end sits lower.',
      'Negative: the rear works deeper than the fork, the rear sits lower.',
      'A difference can be intentional (for example a slacker front on steep tracks), but it changes the geometry.',
      'Read it on aggressive sections, not on flat or climbing parts.',
    ],
    seeAlso: [
      'metric.dynamic_sag',
      'chart.combined_time',
      'analysis.dynamic_balance',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.pack_down',
    title: 'Pack-down',
    shortText:
        'Pack-down is when the suspension does not return fully between close-together hits and gets pushed deeper and deeper into its travel.',
    bullets: [
      'It is evaluated on sequences of repeated medium hits (10-25% of travel) separated by less than 0.8 s.',
      'For each rebound the app checks how much of the lost travel is recovered before the next hit. Recovery below 80% counts as pack-down.',
      'The value is the share of rebounds with low recovery. The lower the better.',
      'Too slow rebound is the main cause; too much compression damping or too much spring preload can contribute.',
      'It is available only if the ride contains enough repeated hits, for example a rough or braking-bump section.',
    ],
    seeAlso: [
      'analysis.rebound_behavior',
      'chart.speed_balance',
      'chart.speed_distribution',
      'analysis.extra_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.harshness',
    title: 'Harshness',
    shortText:
        'An index from 0 to 100 that measures how violent the small hits are. It looks at the fastest short compressions, the ones the rider feels as harshness.',
    bullets: [
      'Only compressions shorter than 20% of travel are considered.',
      'The index grows with the amount of speed above the typical fast hits of the ride, normalized by the ride duration.',
      'A higher index means more frequent and sharper small impacts transmitted to the rider.',
      'It needs at least 100 small hits: otherwise it is shown as not available.',
      'Use it to compare setups on the same trail. Too much compression damping or preload at the start of the stroke makes small hits harsher.',
    ],
    seeAlso: [
      'analysis.impacts',
      'analysis.compression_behavior',
      'chart.speed_distribution',
      'analysis.extra_screen',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),
  HelpTopicText(
    id: 'metric.end_stroke',
    title: 'End-stroke exposure',
    shortText:
        'How much of the ride time the suspension spends near the end of its stroke, and how long each of these events lasts.',
    bullets: [
      'It is based on the same bottom-out threshold used for bottom-out events.',
      'The exposure is the percentage of ride time above the threshold; average, shortest and longest event durations are also shown.',
      'Short events are normal hits at the limit; long or frequent events indicate lack of support at the end of the stroke.',
    ],
    seeAlso: [
      'analysis.bottom_out_behavior',
      'metric.max_travel',
      'chart.travel_distribution',
    ],
    availability: HelpAvailability.quickPopupAndGuide,
  ),

  // ---------------------------------------------------------------------------
  // ON-BOARD DEVICE
  // ---------------------------------------------------------------------------
  HelpTopicText(
    id: 'device.button_and_led',
    title: 'On-board button and LED',
    shortText:
        'The on-board device uses a single button and LED signals for recording and calibration.',
    bullets: [
      'A short button press starts or stops recording.',
      'Press and hold the button for 2 seconds to calibrate the fork.',
      'Press and hold the button for 4 seconds to calibrate the rear shock.',
      'The LED stays solid while recording is active.',
      'The LED blinks slowly when the device is idle and ready.',
      'The LED blinks fast to indicate an error state.',
      'The LED gives a short calibration confirmation pattern when calibration is completed.',
      'The LED uses a medium blink pattern while Wi-Fi download is active.',
    ],
    seeAlso: [
      'calibration.sag_overview',
      'connections.common_connection_problems',
    ],
  ),
  HelpTopicText(
    id: 'device.error_reset',
    title: 'Reset in case of error',
    shortText:
        'If the on-board device enters an error state, reset it and check the system status before using it again.',
    bullets: [
      'Use the reset button if the device does not respond correctly or remains in an error state.',
      'After reset, wait for the normal idle LED pattern before starting a new recording.',
      'If the error remains, check the error code shown in the app and inspect sensor, SD card, and magnet conditions.',
    ],
    seeAlso: [
      'device.button_and_led',
      'connections.common_connection_problems',
    ],
  ),
];
