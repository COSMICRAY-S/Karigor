import '../l10n/translations_bn.dart';
import '../l10n/translations_en.dart';

class AppTranslations {
  static const Map<String, Map<String, String>> _values = {
    'en': translationsEn,
    'bn': translationsBn,
  };

  static String get(String key, String langCode) {
    final lang = _values.containsKey(langCode) ? langCode : 'en';
    return _values[lang]?[key] ?? _values['en']?[key] ?? key;
  }

  static String translateCategory(String categoryName, String langCode) {
    final lower = categoryName.toLowerCase().trim();
    final isBn = langCode == 'bn';

    if (lower.contains('গ্যাস') || lower.contains('gas')) {
      return isBn ? 'গ্যাস লাইন' : 'Gas Line';
    }
    if (lower.contains('ইলেক') || lower.contains('electr')) {
      return isBn ? 'ইলেকট্রিশিয়ান' : 'Electrician';
    }
    if (lower.contains('প্লাম্ব') || lower.contains('plumb')) {
      return isBn ? 'প্লাম্বার' : 'Plumber';
    }
    if (lower.contains('কাঠ') || lower.contains('ছুতার') || lower.contains('carpent')) {
      return isBn ? 'কাঠমিস্ত্রি' : 'Carpenter';
    }
    if (lower.contains('এসি') || lower.contains('ac') || lower.contains('ফ্রিজ')) {
      return isBn ? 'এসি ও ফ্রিজ' : 'AC & Fridge';
    }
    if (lower.contains('রং') || lower.contains('রঙ') || lower.contains('paint')) {
      return isBn ? 'রং মিস্ত্রি' : 'Painter';
    }
    if (lower.contains('দর্জি') || lower.contains('tailor')) {
      return isBn ? 'দর্জি' : 'Tailor';
    }
    if (lower.contains('গাড়ি') || lower.contains('মেকানিক') || lower.contains('mechanic')) {
      return isBn ? 'গাড়ি মেকানিক' : 'Auto Mechanic';
    }
    if (lower.contains('যন্ত্র') || lower.contains('appliance')) {
      return isBn ? 'গৃহস্থালি যন্ত্রপাতি' : 'Home Appliances';
    }
    if (lower.contains('রাজ') || lower.contains('mason')) {
      return isBn ? 'রাজমিস্ত্রি' : 'Mason';
    }
    if (lower.contains('ওয়েল্ড') || lower.contains('weld')) {
      return isBn ? 'ওয়েল্ডার' : 'Welder';
    }
    if (lower.contains('ক্লিন') || lower.contains('clean')) {
      return isBn ? 'ক্লিনিং' : 'Cleaning';
    }
    return categoryName;
  }

  static String translateStatus(String status, String langCode) {
    final isBn = langCode == 'bn';
    switch (status.toLowerCase()) {
      case 'open':
        return isBn ? 'উন্মুক্ত' : 'Open';
      case 'pending':
        return isBn ? 'অপেক্ষমান' : 'Pending';
      case 'booked':
        return isBn ? 'বুকড' : 'Booked';
      case 'confirmed':
        return isBn ? 'নিশ্চিত' : 'Booked';
      case 'in_progress':
        return isBn ? 'চলমান' : 'In Progress';
      case 'accepted':
        return isBn ? 'গৃহীত' : 'Accepted';
      case 'rejected':
        return isBn ? 'প্রত্যাখ্যাত' : 'Rejected';
      case 'completed':
        return isBn ? 'সম্পন্ন' : 'Completed';
      case 'cancelled':
        return isBn ? 'বাতিল' : 'Cancelled';
      default:
        return status;
    }
  }
}
