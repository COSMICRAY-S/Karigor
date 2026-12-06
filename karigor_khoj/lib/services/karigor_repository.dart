import 'package:flutter/foundation.dart';
import '../models/provider_model.dart';
import 'api_service.dart';

class KarigorRepository extends ChangeNotifier {
  static final KarigorRepository _instance = KarigorRepository._internal();
  factory KarigorRepository() => _instance;
  KarigorRepository._internal();

  final List<ProviderModel> _allProviders = [];
  bool _isLoading = false;
  String? _lastError;
  String? _selectedCategory;
  String _currentSort = 'status';

  List<ProviderModel> get allProviders => List.unmodifiable(_allProviders);
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  String? get selectedCategory => _selectedCategory;
  String get currentSort => _currentSort;

  Future<void> fetchFromBackend({
    double? lat,
    double? lng,
    String? category,
    String? search,
    String? division,
    String? district,
    String? upazila,
    String? location,
    String? sort,
  }) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();
    try {
      final backendList = await ApiService.getProviders(
        category: category,
        search: search,
        division: division,
        district: district,
        upazila: upazila,
        location: location,
        lat: lat,
        lng: lng,
        sort: sort ?? _currentSort,
      );
      _allProviders
        ..clear()
        ..addAll(backendList);
    } catch (e) {
      _lastError = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  List<ProviderModel> getFilteredProviders({String? category, String? sort}) {
    final cat = category ?? _selectedCategory;
    final s = sort ?? _currentSort;

    var list = _allProviders.toList();

    if (cat != null && cat.isNotEmpty && cat != 'সব' && cat != 'সব ধরন') {
      list = list.where((k) {
        final c = k.category.toLowerCase();
        final t = k.professionalTitle.toLowerCase();
        final target = cat.toLowerCase();
        if (target.contains('গ্যাস') && c.contains('গ্যাস')) return true;
        if (target.contains('ইলেকট্রিক') && c.contains('ইলেকট্রিক')) return true;
        if (target.contains('প্লাম্ব') && c.contains('প্লাম্ব')) return true;
        if ((target.contains('কাঠ') || target.contains('ছুতার')) &&
            (c.contains('কাঠ') || c.contains('ছুতার'))) {
          return true;
        }
        if (target.contains('ac') || target.contains('এসি')) {
          return c.contains('ac') || c.contains('এসি');
        }
        if (target.contains('রং') && c.contains('রং')) return true;
        return c.contains(target) || t.contains(target);
      }).toList();
    }

    if (s == 'status') {
      list.sort((a, b) {
        if (a.isOnline != b.isOnline) {
          return b.isOnline ? 1 : -1;
        }
        return (a.distance ?? double.infinity).compareTo(b.distance ?? double.infinity);
      });
    } else if (s == 'distance') {
      list.sort((a, b) => (a.distance ?? double.infinity).compareTo(b.distance ?? double.infinity));
    } else if (s == 'rating') {
      list.sort((a, b) => b.rating.compareTo(a.rating));
    }

    return list;
  }

  void setCategoryFilter(String? category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSort(String sort) {
    _currentSort = sort;
    notifyListeners();
  }
}
