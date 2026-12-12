// lib/utils/company_contact.dart
// Tensei Tech's contact details, shown on About App and Help & Support.
// Change them here and both screens follow.

import 'package:flutter/foundation.dart';

class CompanyContact {
  CompanyContact._();

  static const String name = 'Tensei Tech Pvt Ltd';

  static const String email = 'contact@tenseitech.com';
  static const String phoneDisplay = '+91 93595 03874';
  static const String phoneDial = '+919359503874';
  static const String website = 'tenseitech.com';
  static const String websiteUrl = 'https://tenseitech.com/';

  /// Opens a new mail to [email]: Gmail compose on web, the mail app elsewhere.
  static String emailUri({String subject = 'PMS Support Request'}) {
    final s = Uri.encodeComponent(subject);
    return kIsWeb
        ? 'https://mail.google.com/mail/?view=cm&fs=1&to=$email&su=$s'
        : 'mailto:$email?subject=$s';
  }

  static const String phoneUri = 'tel:$phoneDial';
}
