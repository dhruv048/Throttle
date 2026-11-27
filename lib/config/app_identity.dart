/// The app's id on the stores, which OpenStreetMap's services ask clients
/// to name themselves by.
const appPackage = 'com.wheelsclub.app';

/// Throttle's website (the landing site, `../throttle_landing`), which serves
/// `/privacy` and `/terms`. Both stores require these links in the app (the
/// Pro page and Settings show them), so set this before a store build, e.g.
/// 'https://throttle.example'. Empty: the links are hidden.
const siteUrl = 'https://www.ridethrottle.app/';

/// The privacy policy, or null until [siteUrl] is set.
Uri? get privacyPolicyUrl =>
    siteUrl.isEmpty ? null : Uri.parse('$siteUrl/privacy');

/// The terms of use (the subscription's EULA), or null until [siteUrl] is
/// set.
Uri? get termsUrl => siteUrl.isEmpty ? null : Uri.parse('$siteUrl/terms');
