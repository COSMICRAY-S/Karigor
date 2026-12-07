import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/bangladesh_locations.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';

class BangladeshLocationSelector extends StatelessWidget {
  final String? division;
  final String? district;
  final String? upazila;
  final ValueChanged<String?> onDivisionChanged;
  final ValueChanged<String?> onDistrictChanged;
  final ValueChanged<String?> onUpazilaChanged;
  final TextEditingController? areaController;
  final TextEditingController? addressController;
  final bool showAddressField;
  final bool allowClearAll;

  const BangladeshLocationSelector({
    super.key,
    required this.division,
    required this.district,
    required this.upazila,
    required this.onDivisionChanged,
    required this.onDistrictChanged,
    required this.onUpazilaChanged,
    this.areaController,
    this.addressController,
    this.showAddressField = true,
    this.allowClearAll = false,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final primaryColor = Theme.of(context).colorScheme.primary;
    const divisions = BangladeshLocations.divisions;
    final selectedDiv = BangladeshLocations.findDivision(division)?.nameEn;
    final districts = selectedDiv != null
        ? BangladeshLocations.districtsForDivision(selectedDiv)
        : const <BdDistrict>[];
    final selectedDist =
        districts.any((d) => d.nameEn == district) ? district : null;
    final upazilas = selectedDist != null
        ? BangladeshLocations.upazilasForDistrict(selectedDist, divisionName: selectedDiv)
        : const <String>[];
    final selectedUp = upazilas.contains(upazila) ? upazila : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String?>(
          initialValue: selectedDiv,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: lang.t('division_label'),
            prefixIcon: Icon(Icons.map_outlined, color: primaryColor),
          ),
          items: [
            if (allowClearAll)
              DropdownMenuItem<String?>(
                value: null,
                child: Text(lang.t('all_divisions')),
              ),
            ...divisions.map(
              (div) => DropdownMenuItem<String?>(
                value: div.nameEn,
                child: Text(div.label(lang.isBengali)),
              ),
            ),
          ],
          onChanged: (val) {
            onDivisionChanged(val);
            onDistrictChanged(null);
            onUpazilaChanged(null);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: selectedDist,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: lang.t('district_label'),
            prefixIcon: Icon(Icons.location_city_outlined, color: primaryColor),
          ),
          items: [
            if (allowClearAll || districts.isEmpty)
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  districts.isEmpty ? lang.t('select_division_first') : lang.t('all_districts'),
                ),
              ),
            ...districts.map(
              (dist) => DropdownMenuItem<String?>(
                value: dist.nameEn,
                child: Text(dist.label(lang.isBengali)),
              ),
            ),
          ],
          onChanged: districts.isEmpty
              ? null
              : (val) {
                  onDistrictChanged(val);
                  onUpazilaChanged(null);
                },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: selectedUp,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: lang.t('upazila_label'),
            prefixIcon: Icon(Icons.place_outlined, color: primaryColor),
          ),
          items: [
            if (allowClearAll || upazilas.isEmpty)
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  upazilas.isEmpty ? lang.t('select_district_first') : lang.t('all_upazilas'),
                ),
              ),
            ...upazilas.map(
              (up) => DropdownMenuItem<String?>(
                value: up,
                child: Text(up),
              ),
            ),
          ],
          onChanged: upazilas.isEmpty ? null : onUpazilaChanged,
        ),
        if (areaController != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: areaController,
            decoration: InputDecoration(
              labelText: lang.t('area_union_label'),
              hintText: lang.t('area_union_hint'),
              prefixIcon: const Icon(Icons.pin_drop_outlined, color: AppColors.inkSoft),
            ),
          ),
        ],
        if (showAddressField && addressController != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: addressController,
            decoration: InputDecoration(
              labelText: lang.t('detailed_address_optional_label'),
              hintText: lang.t('detailed_address_hint'),
              prefixIcon: const Icon(Icons.home_outlined, color: AppColors.inkSoft),
            ),
          ),
        ],
      ],
    );
  }
}
