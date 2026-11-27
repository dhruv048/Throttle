/// Copy this file to `env.dart` and fill in your project values.
/// Then update `supabase_config.dart` to import Env from `env.dart`,
/// or keep using `--dart-define` (preferred for CI).
class Env {
  static const supabaseUrl = 'https://YOUR_PROJECT.supabase.co';
  static const supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';
  static const googleWebClientId =
      'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com';
  static const googleIosClientId =
      'YOUR_IOS_CLIENT_ID.apps.googleusercontent.com';

  // RevenueCat public SDK keys (Project settings → API keys): appl_… and
  // goog_…. Safe to ship. Empty: Throttle Pro can't be bought in the app.
  static const revenueCatAppleKey = '';
  static const revenueCatGoogleKey = '';
}
