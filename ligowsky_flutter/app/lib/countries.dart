// The Profile page's country list (Swift: `Countries`, from `Locale.Region.isoRegions` named in the phone's
// language). Dart has no region names without a package, so the list is the ISO 3166-1 alpha-2 codes with their
// English short names; the stored value is the code, as in Swift, so an account reads the same on both. Pure Dart.
// Android adds each country's calling code, flag and mobile number length, for the two fields of Create account.

/// One country.
final class Country {
  /// [code] and [name].
  const Country(this.code, this.name);

  /// ISO 3166-1 alpha-2 ("IN").
  final String code;

  /// English name ("India").
  final String name;
}

/// ISO 3166-1 alpha-2 regions.
abstract final class Countries {
  /// Every region, by name.
  static final List<Country> all = [for (final MapEntry(key: code, value: name) in _names.entries) Country(code, name)]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// True for a two-letter code of the list.
  static bool isRegion(String code) => _names.containsKey(code);

  /// The name of [code], or the code itself.
  static String name(String code) => _names[code] ?? code;

  /// The countries with a calling code, by name: the choices beside the mobile number.
  static final List<Country> dialing = [
    for (final c in all)
      if (_dial.containsKey(c.code)) c,
  ];

  /// The calling code of [code] without the plus ("91"), or null for a region that has none of its own.
  static String? dialCode(String code) => _dial[code];

  /// The flag of [code] as an emoji: the two regional indicator letters, which the phone draws as the flag.
  static String flag(String code) => code.length == 2 && isRegion(code)
      ? String.fromCharCodes([for (final unit in code.codeUnits) 0x1F1E6 + unit - 0x41])
      : '';

  /// Fewest and most digits of a mobile number in [code], without the calling code and without a leading 0.
  /// Exact for the countries of [_mobileDigits] and for the +1 countries (10); for the rest the limits of E.164:
  /// 15 digits with the calling code, 8 at least.
  static ({int min, int max}) mobileDigits(String code) {
    final known = _mobileDigits[code];
    if (known != null) return (min: known.$1, max: known.$2);
    final dial = _dial[code] ?? '';
    if (dial == '1') return (min: 10, max: 10);
    final least = 8 - dial.length;
    return (min: least < 6 ? 6 : least, max: 15 - dial.length);
  }

  /// "10 digits", "9 to 10 digits".
  static String mobileDigitsText(String code) {
    final d = mobileDigits(code);
    return d.min == d.max ? '${d.min} digits' : '${d.min} to ${d.max} digits';
  }

  // ITU-T E.164 country calling codes. Regions with no code of their own (uninhabited territories) are left out.
  static const _dial = <String, String>{
    'AD': '376', 'AE': '971', 'AF': '93', 'AG': '1', 'AI': '1', 'AL': '355', 'AM': '374', 'AO': '244', //
    'AQ': '672', 'AR': '54', 'AS': '1', 'AT': '43', 'AU': '61', 'AW': '297', 'AX': '358', 'AZ': '994',
    'BA': '387', 'BB': '1', 'BD': '880', 'BE': '32', 'BF': '226', 'BG': '359', 'BH': '973', 'BI': '257',
    'BJ': '229', 'BL': '590', 'BM': '1', 'BN': '673', 'BO': '591', 'BQ': '599', 'BR': '55', 'BS': '1',
    'BT': '975', 'BW': '267', 'BY': '375', 'BZ': '501', 'CA': '1', 'CC': '61', 'CD': '243', 'CF': '236',
    'CG': '242', 'CH': '41', 'CI': '225', 'CK': '682', 'CL': '56', 'CM': '237', 'CN': '86', 'CO': '57',
    'CR': '506', 'CU': '53', 'CV': '238', 'CW': '599', 'CX': '61', 'CY': '357', 'CZ': '420', 'DE': '49',
    'DJ': '253', 'DK': '45', 'DM': '1', 'DO': '1', 'DZ': '213', 'EC': '593', 'EE': '372', 'EG': '20',
    'EH': '212', 'ER': '291', 'ES': '34', 'ET': '251', 'FI': '358', 'FJ': '679', 'FK': '500', 'FM': '691',
    'FO': '298', 'FR': '33', 'GA': '241', 'GB': '44', 'GD': '1', 'GE': '995', 'GF': '594', 'GG': '44',
    'GH': '233', 'GI': '350', 'GL': '299', 'GM': '220', 'GN': '224', 'GP': '590', 'GQ': '240', 'GR': '30',
    'GS': '500', 'GT': '502', 'GU': '1', 'GW': '245', 'GY': '592', 'HK': '852', 'HN': '504', 'HR': '385',
    'HT': '509', 'HU': '36', 'ID': '62', 'IE': '353', 'IL': '972', 'IM': '44', 'IN': '91', 'IO': '246',
    'IQ': '964', 'IR': '98', 'IS': '354', 'IT': '39', 'JE': '44', 'JM': '1', 'JO': '962', 'JP': '81',
    'KE': '254', 'KG': '996', 'KH': '855', 'KI': '686', 'KM': '269', 'KN': '1', 'KP': '850', 'KR': '82',
    'KW': '965', 'KY': '1', 'KZ': '7', 'LA': '856', 'LB': '961', 'LC': '1', 'LI': '423', 'LK': '94',
    'LR': '231', 'LS': '266', 'LT': '370', 'LU': '352', 'LV': '371', 'LY': '218', 'MA': '212', 'MC': '377',
    'MD': '373', 'ME': '382', 'MF': '590', 'MG': '261', 'MH': '692', 'MK': '389', 'ML': '223', 'MM': '95',
    'MN': '976', 'MO': '853', 'MP': '1', 'MQ': '596', 'MR': '222', 'MS': '1', 'MT': '356', 'MU': '230',
    'MV': '960', 'MW': '265', 'MX': '52', 'MY': '60', 'MZ': '258', 'NA': '264', 'NC': '687', 'NE': '227',
    'NF': '672', 'NG': '234', 'NI': '505', 'NL': '31', 'NO': '47', 'NP': '977', 'NR': '674', 'NU': '683',
    'NZ': '64', 'OM': '968', 'PA': '507', 'PE': '51', 'PF': '689', 'PG': '675', 'PH': '63', 'PK': '92',
    'PL': '48', 'PM': '508', 'PN': '64', 'PR': '1', 'PS': '970', 'PT': '351', 'PW': '680', 'PY': '595',
    'QA': '974', 'RE': '262', 'RO': '40', 'RS': '381', 'RU': '7', 'RW': '250', 'SA': '966', 'SB': '677',
    'SC': '248', 'SD': '249', 'SE': '46', 'SG': '65', 'SH': '290', 'SI': '386', 'SJ': '47', 'SK': '421',
    'SL': '232', 'SM': '378', 'SN': '221', 'SO': '252', 'SR': '597', 'SS': '211', 'ST': '239', 'SV': '503',
    'SX': '1', 'SY': '963', 'SZ': '268', 'TC': '1', 'TD': '235', 'TG': '228', 'TH': '66', 'TJ': '992',
    'TK': '690', 'TL': '670', 'TM': '993', 'TN': '216', 'TO': '676', 'TR': '90', 'TT': '1', 'TV': '688',
    'TW': '886', 'TZ': '255', 'UA': '380', 'UG': '256', 'US': '1', 'UY': '598', 'UZ': '998', 'VA': '39',
    'VC': '1', 'VE': '58', 'VG': '1', 'VI': '1', 'VN': '84', 'VU': '678', 'WF': '681', 'WS': '685',
    'XK': '383', 'YE': '967', 'YT': '262', 'ZA': '27', 'ZM': '260', 'ZW': '263',
  };

  // Digits of a mobile number (fewest, most), without the calling code and the leading 0, for the countries where
  // the length is settled. A country not listed here takes the E.164 limits in [mobileDigits].
  static const _mobileDigits = <String, (int, int)>{
    'IN': (10, 10), 'GB': (10, 10), 'AU': (9, 9), 'NZ': (8, 10), 'FR': (9, 9), 'DE': (10, 11), 'IT': (9, 10), //
    'ES': (9, 9), 'PT': (9, 9), 'NL': (9, 9), 'BE': (9, 9), 'CH': (9, 9), 'SE': (7, 9), 'NO': (8, 8),
    'DK': (8, 8), 'IE': (9, 9), 'PL': (9, 9), 'CZ': (9, 9), 'SK': (9, 9), 'HU': (9, 9), 'RO': (9, 9),
    'BG': (9, 9), 'GR': (10, 10), 'TR': (10, 10), 'RU': (10, 10), 'KZ': (10, 10), 'UA': (9, 9), 'CN': (11, 11),
    'JP': (10, 10), 'KR': (9, 10), 'HK': (8, 8), 'MO': (8, 8), 'TW': (9, 9), 'SG': (8, 8), 'MY': (9, 10),
    'TH': (9, 9), 'VN': (9, 9), 'ID': (9, 12), 'PH': (10, 10), 'PK': (10, 10), 'BD': (10, 10), 'LK': (9, 9),
    'NP': (10, 10), 'AE': (9, 9), 'SA': (9, 9), 'QA': (8, 8), 'KW': (8, 8), 'BH': (8, 8), 'OM': (8, 8),
    'IL': (9, 9), 'EG': (10, 10), 'ZA': (9, 9), 'NG': (10, 10), 'KE': (9, 9), 'GH': (9, 9), 'TZ': (9, 9),
    'UG': (9, 9), 'ET': (9, 9), 'MA': (9, 9), 'DZ': (9, 9), 'TN': (8, 8), 'BR': (10, 11), 'AR': (10, 10),
    'MX': (10, 10), 'CO': (10, 10), 'CL': (9, 9), 'PE': (9, 9), 'VE': (10, 10), 'MV': (7, 7), 'BT': (8, 8),
    'AF': (9, 9), 'IR': (10, 10), 'IQ': (10, 10), 'JO': (9, 9), 'LB': (7, 8), 'CY': (8, 8), 'MT': (8, 8),
    'IS': (7, 7), 'LU': (9, 9), 'EE': (7, 8), 'LV': (8, 8), 'LT': (8, 8), 'HR': (8, 9), 'SI': (8, 8),
    'RS': (8, 9),
  };

  static const _names = <String, String>{
    'AD': 'Andorra', 'AE': 'United Arab Emirates', 'AF': 'Afghanistan', 'AG': 'Antigua and Barbuda', //
    'AI': 'Anguilla', 'AL': 'Albania', 'AM': 'Armenia', 'AO': 'Angola', 'AQ': 'Antarctica', 'AR': 'Argentina',
    'AS': 'American Samoa', 'AT': 'Austria', 'AU': 'Australia', 'AW': 'Aruba', 'AX': 'Åland Islands',
    'AZ': 'Azerbaijan', 'BA': 'Bosnia and Herzegovina', 'BB': 'Barbados', 'BD': 'Bangladesh', 'BE': 'Belgium',
    'BF': 'Burkina Faso', 'BG': 'Bulgaria', 'BH': 'Bahrain', 'BI': 'Burundi', 'BJ': 'Benin',
    'BL': 'Saint Barthélemy', 'BM': 'Bermuda', 'BN': 'Brunei', 'BO': 'Bolivia', 'BQ': 'Caribbean Netherlands',
    'BR': 'Brazil', 'BS': 'Bahamas', 'BT': 'Bhutan', 'BV': 'Bouvet Island', 'BW': 'Botswana', 'BY': 'Belarus',
    'BZ': 'Belize', 'CA': 'Canada', 'CC': 'Cocos (Keeling) Islands', 'CD': 'Congo - Kinshasa',
    'CF': 'Central African Republic', 'CG': 'Congo - Brazzaville', 'CH': 'Switzerland', 'CI': 'Côte d’Ivoire',
    'CK': 'Cook Islands', 'CL': 'Chile', 'CM': 'Cameroon', 'CN': 'China', 'CO': 'Colombia', 'CR': 'Costa Rica',
    'CU': 'Cuba', 'CV': 'Cape Verde', 'CW': 'Curaçao', 'CX': 'Christmas Island', 'CY': 'Cyprus', 'CZ': 'Czechia',
    'DE': 'Germany', 'DJ': 'Djibouti', 'DK': 'Denmark', 'DM': 'Dominica', 'DO': 'Dominican Republic',
    'DZ': 'Algeria', 'EC': 'Ecuador', 'EE': 'Estonia', 'EG': 'Egypt', 'EH': 'Western Sahara', 'ER': 'Eritrea',
    'ES': 'Spain', 'ET': 'Ethiopia', 'FI': 'Finland', 'FJ': 'Fiji', 'FK': 'Falkland Islands', 'FM': 'Micronesia',
    'FO': 'Faroe Islands', 'FR': 'France', 'GA': 'Gabon', 'GB': 'United Kingdom', 'GD': 'Grenada', 'GE': 'Georgia',
    'GF': 'French Guiana', 'GG': 'Guernsey', 'GH': 'Ghana', 'GI': 'Gibraltar', 'GL': 'Greenland', 'GM': 'Gambia',
    'GN': 'Guinea', 'GP': 'Guadeloupe', 'GQ': 'Equatorial Guinea', 'GR': 'Greece',
    'GS': 'South Georgia and South Sandwich Islands', 'GT': 'Guatemala', 'GU': 'Guam', 'GW': 'Guinea-Bissau',
    'GY': 'Guyana', 'HK': 'Hong Kong', 'HM': 'Heard and McDonald Islands', 'HN': 'Honduras', 'HR': 'Croatia',
    'HT': 'Haiti', 'HU': 'Hungary', 'ID': 'Indonesia', 'IE': 'Ireland', 'IL': 'Israel', 'IM': 'Isle of Man',
    'IN': 'India', 'IO': 'British Indian Ocean Territory', 'IQ': 'Iraq', 'IR': 'Iran', 'IS': 'Iceland',
    'IT': 'Italy', 'JE': 'Jersey', 'JM': 'Jamaica', 'JO': 'Jordan', 'JP': 'Japan', 'KE': 'Kenya',
    'KG': 'Kyrgyzstan', 'KH': 'Cambodia', 'KI': 'Kiribati', 'KM': 'Comoros', 'KN': 'Saint Kitts and Nevis',
    'KP': 'North Korea', 'KR': 'South Korea', 'KW': 'Kuwait', 'KY': 'Cayman Islands', 'KZ': 'Kazakhstan',
    'LA': 'Laos', 'LB': 'Lebanon', 'LC': 'Saint Lucia', 'LI': 'Liechtenstein', 'LK': 'Sri Lanka', 'LR': 'Liberia',
    'LS': 'Lesotho', 'LT': 'Lithuania', 'LU': 'Luxembourg', 'LV': 'Latvia', 'LY': 'Libya', 'MA': 'Morocco',
    'MC': 'Monaco', 'MD': 'Moldova', 'ME': 'Montenegro', 'MF': 'Saint Martin', 'MG': 'Madagascar',
    'MH': 'Marshall Islands', 'MK': 'North Macedonia', 'ML': 'Mali', 'MM': 'Myanmar', 'MN': 'Mongolia',
    'MO': 'Macao', 'MP': 'Northern Mariana Islands', 'MQ': 'Martinique', 'MR': 'Mauritania', 'MS': 'Montserrat',
    'MT': 'Malta', 'MU': 'Mauritius', 'MV': 'Maldives', 'MW': 'Malawi', 'MX': 'Mexico', 'MY': 'Malaysia',
    'MZ': 'Mozambique', 'NA': 'Namibia', 'NC': 'New Caledonia', 'NE': 'Niger', 'NF': 'Norfolk Island',
    'NG': 'Nigeria', 'NI': 'Nicaragua', 'NL': 'Netherlands', 'NO': 'Norway', 'NP': 'Nepal', 'NR': 'Nauru',
    'NU': 'Niue', 'NZ': 'New Zealand', 'OM': 'Oman', 'PA': 'Panama', 'PE': 'Peru', 'PF': 'French Polynesia',
    'PG': 'Papua New Guinea', 'PH': 'Philippines', 'PK': 'Pakistan', 'PL': 'Poland',
    'PM': 'Saint Pierre and Miquelon', 'PN': 'Pitcairn Islands', 'PR': 'Puerto Rico', 'PS': 'Palestine',
    'PT': 'Portugal', 'PW': 'Palau', 'PY': 'Paraguay', 'QA': 'Qatar', 'RE': 'Réunion', 'RO': 'Romania',
    'RS': 'Serbia', 'RU': 'Russia', 'RW': 'Rwanda', 'SA': 'Saudi Arabia', 'SB': 'Solomon Islands',
    'SC': 'Seychelles', 'SD': 'Sudan', 'SE': 'Sweden', 'SG': 'Singapore', 'SH': 'Saint Helena', 'SI': 'Slovenia',
    'SJ': 'Svalbard and Jan Mayen', 'SK': 'Slovakia', 'SL': 'Sierra Leone', 'SM': 'San Marino', 'SN': 'Senegal',
    'SO': 'Somalia', 'SR': 'Suriname', 'SS': 'South Sudan', 'ST': 'São Tomé and Príncipe', 'SV': 'El Salvador',
    'SX': 'Sint Maarten', 'SY': 'Syria', 'SZ': 'Eswatini', 'TC': 'Turks and Caicos Islands', 'TD': 'Chad',
    'TF': 'French Southern Territories', 'TG': 'Togo', 'TH': 'Thailand', 'TJ': 'Tajikistan', 'TK': 'Tokelau',
    'TL': 'Timor-Leste', 'TM': 'Turkmenistan', 'TN': 'Tunisia', 'TO': 'Tonga', 'TR': 'Türkiye',
    'TT': 'Trinidad and Tobago', 'TV': 'Tuvalu', 'TW': 'Taiwan', 'TZ': 'Tanzania', 'UA': 'Ukraine', 'UG': 'Uganda',
    'UM': 'U.S. Outlying Islands', 'US': 'United States', 'UY': 'Uruguay', 'UZ': 'Uzbekistan',
    'VA': 'Vatican City', 'VC': 'Saint Vincent and the Grenadines', 'VE': 'Venezuela',
    'VG': 'British Virgin Islands', 'VI': 'U.S. Virgin Islands', 'VN': 'Vietnam', 'VU': 'Vanuatu',
    'WF': 'Wallis and Futuna', 'WS': 'Samoa', 'XK': 'Kosovo', 'YE': 'Yemen', 'YT': 'Mayotte', 'ZA': 'South Africa',
    'ZM': 'Zambia', 'ZW': 'Zimbabwe',
  };
}
