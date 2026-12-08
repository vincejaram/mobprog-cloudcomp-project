import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class EmailCheckResult {
  final bool isValid;
  final String message;

  const EmailCheckResult({
    required this.isValid,
    this.message = '',
  });
}

class EmailValidationService {
  // local blocklist para ma-block agad common burner/fake domains kahit sa web
  static const Set<String> _blockedDomains = {
    'mailinator.com',
    'tempmail.com',
    'temp-mail.org',
    'guerrillamail.com',
    '10minutemail.com',
    'yopmail.com',
    'fakeinbox.com',
    'throwawaymail.com',
    'trashmail.com',
    'sharklasers.com',
    'getnada.com',
    'dispostable.com',
    'maildrop.cc',
    'example.com',
    'example.org',
    'example.net',
    'test.com',
    'fake.com',
    'invalid.com',
  };

  //to validate domain mx records using disify 
  static Future<EmailCheckResult> validateEmailAddress(String rawEmail) async {
    var trimmed = rawEmail.trim().toLowerCase();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      return const EmailCheckResult(
        isValid: false,
        message: 'Please enter a valid email address.',
      );
    }

    var parts = trimmed.split('@');
    if (parts.length != 2 || parts[0].isEmpty || !parts[1].contains('.')) {
      return const EmailCheckResult(
        isValid: false,
        message: 'Please enter a valid email address.',
      );
    }

    var domain = parts[1];
    if (_blockedDomains.contains(domain)) {
      return const EmailCheckResult(
        isValid: false,
        message: 'Disposable or fake email domains are not allowed.',
      );
    }

    // check real domain mx records using Google DNS-over-HTTPS (made it work sa Flutter Web n Mobile)
    try {
      var dnsUri = Uri.parse('https://dns.google/resolve?name=$domain&type=MX');
      var dnsRes = await http.get(dnsUri).timeout(const Duration(seconds: 4));

      if (dnsRes.statusCode == 200) {
        var dnsData = jsonDecode(dnsRes.body) as Map<String, dynamic>;
        int status = dnsData['Status'] is int ? dnsData['Status'] as int : 0;
        var answers = dnsData['Answer'];

        //status != 0 or walang MX Answer means hindi real email domain
        if (status != 0 || answers == null || (answers is List && answers.isEmpty)) {
          return const EmailCheckResult(
            isValid: false,
            message: 'That email domain does not exist or cannot receive emails.',
          );
        }
      }
    } catch (e) {
      debugPrint('Google DNS MX check note: $e');
    }

    // check uli using disify API for disposable email detection
    try {
      var encoded = Uri.encodeComponent(trimmed);
      var uri = Uri.parse('https://disify.com/api/email/$encoded');
      var response = await http.get(uri).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        var decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['format'] == false) {
          return const EmailCheckResult(
            isValid: false,
            message: 'Please enter a valid email address.',
          );
        }
        if (decoded['disposable'] == true) {
          return const EmailCheckResult(
            isValid: false,
            message: 'Disposable or temporary email addresses are not allowed.',
          );
        }
        if (decoded['dns'] == false) {
          return const EmailCheckResult(
            isValid: false,
            message: 'That email domain cannot receive emails. Check for typos.',
          );
        }
      }
    } catch (e) {
      debugPrint('Disify check note (CORS/offline): $e');
    }

    return const EmailCheckResult(isValid: true);
  }
}