/// Agency configuration — central runtime settings loaded from JSON.
///
/// These are generic FOSS-safe defaults. When the app boots, [AppConfig.load]
/// overrides these fields dynamically from:
///   - `assets/config/config.json`  (private, gitignored — your real credentials)
///   - `assets/config/config.demo.json` (public demo fallback for new contributors)
///
/// New contributor? Copy `assets/config/config.demo.json` to `assets/config/config.json`
/// and fill in your own agency details. Never commit config.json.
class AgencyConfig {
  // ─── BRAND & PORTAL IDENTITY ───
  static String agencyName = 'MY AGENCY';
  static String portalTitle = 'CreatorOps ERP';
  static String legalEntity = 'My Agency Pvt Ltd';
  static String location = 'City, State, Country';
  static String defaultCity = 'City';
  static String websiteUrl = 'myagency.com';

  // ─── ADMIN PROFILE & GREETINGS ───
  static String adminDisplayName = 'Agency Admin';
  static String adminGreetingName = 'Admin';

  // ─── AUTHENTICATION GATE ───
  // Fail-closed by default; config.demo.json explicitly sets false for demo mode.
  static bool loginRequired = true;

  // ─── REGIONAL, CURRENCY & TAX DEFAULTS ───
  static String currencySymbol = '₹';
  static String pdfCurrencyPrefix = 'Rs. ';
  static String currencyLocale = 'en_IN';
  static String taxLabel = 'GST';
  static double taxRate = 0.18;
  static String phoneDialPrefix = '+91';

  // ─── BILLING & COMPLIANCE ───
  static String bankName = 'Commercial Bank';
  static String accountNumber = '000000000000';
  static String ifscCode = 'DEMO0000000';
  static String upiId = 'agency@demo';
  static String gstNumber = '18XXXXX0000X1Z5';

  /// Initializes agency configuration from loaded configuration dictionary.
  static void initFromMap(Map<String, dynamic>? data) {
    if (data == null) return;
    agencyName = data['agencyName'] as String? ?? agencyName;
    portalTitle = data['portalTitle'] as String? ?? portalTitle;
    legalEntity = data['legalEntity'] as String? ?? legalEntity;
    location = data['location'] as String? ?? location;
    defaultCity = data['defaultCity'] as String? ?? defaultCity;
    websiteUrl = data['websiteUrl'] as String? ?? websiteUrl;
    adminDisplayName = data['adminDisplayName'] as String? ?? adminDisplayName;
    adminGreetingName =
        data['adminGreetingName'] as String? ?? adminGreetingName;
    if (data['loginRequired'] is bool) {
      loginRequired = data['loginRequired'] as bool;
    }
    currencySymbol = data['currencySymbol'] as String? ?? currencySymbol;
    pdfCurrencyPrefix =
        data['pdfCurrencyPrefix'] as String? ?? pdfCurrencyPrefix;
    currencyLocale = data['currencyLocale'] as String? ?? currencyLocale;
    taxLabel = data['taxLabel'] as String? ?? taxLabel;
    if (data['taxRate'] is num) {
      final parsedRate = (data['taxRate'] as num).toDouble();
      if (parsedRate >= 0 && parsedRate <= 1.0) {
        taxRate = parsedRate;
      }
    }
    phoneDialPrefix = data['phoneDialPrefix'] as String? ?? phoneDialPrefix;
    bankName = data['bankName'] as String? ?? bankName;
    accountNumber = data['accountNumber'] as String? ?? accountNumber;
    ifscCode = data['ifscCode'] as String? ?? ifscCode;
    upiId = data['upiId'] as String? ?? upiId;
    gstNumber = data['gstNumber'] as String? ?? gstNumber;
  }
}
