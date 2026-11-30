import 'dart:convert';
import 'package:http/http.dart' as http;
import 'category_lvl1.dart';
import 'category_lvl2.dart';
import 'category_lvl3.dart';
import 'menu_items.dart';

class ServerMasterSync {
  ServerMasterSync({http.Client? client, String? baseUrl})
    : _level1 = CategoryLvl1Api(client: client, baseUrl: baseUrl),
      _level2 = CategoryLvl2Api(client: client, baseUrl: baseUrl),
      _level3 = CategoryLvl3Api(client: client, baseUrl: baseUrl),
      _menu = MenuItemsApi(client: client, baseUrl: baseUrl);

  final CategoryLvl1Api _level1;
  final CategoryLvl2Api _level2;
  final CategoryLvl3Api _level3;
  final MenuItemsApi _menu;
  final List<Map<String, dynamic>> _level3Records = [];

  Future<int> saveLevel1(List<Map<String, dynamic>> rows) => _save(
    rows,
    _level1.getCategories,
    const ['Cat_Code'],
    (r) => _level1.createCategory(
      catCode: r.requiredText('Cat_Code'),
      catName: r.requiredText('Cat_Name'),
      catType: r.text('Cat_Type'),
      colorCode: r.text('Color_Code'),
      catImage: r.text('Cat_Image'),
      displayOrderId: r.integer('Display_Order_ID'),
      dine: r.integer('Dine'),
      delivery: r.integer('Delivery'),
      takeAway: r.integer('TakeAway'),
    ),
  );

  Future<int> saveLevel2(List<Map<String, dynamic>> rows) => _save(
    rows,
    _level2.getCategories,
    const ['Cat_Code', 'Cat_Lv2_Code'],
    (r) => _level2.createCategory(
      catCode: r.requiredText('Cat_Code'),
      catLv2Code: r.requiredText('Cat_Lv2_Code'),
      catLv2Name: r.requiredText('Cat_Lv2_Name'),
      displayOrderId: r.integer('Display_Order_ID'),
    ),
  );

  Future<int> saveLevel3(List<Map<String, dynamic>> rows) => _save(
    rows,
    _level3.getCategories,
    const ['Cat_Code', 'Cat_Lv2_Code', 'Cat_Lv3_Code'],
    (r) async {
      _level3Records.add({
        'Cat_Code': r.requiredText('Cat_Code'),
        'Cat_Lv2_Code': r.requiredText('Cat_Lv2_Code'),
        'Cat_Lv3_Code': r.requiredText('Cat_Lv3_Code'),
      });
      await _level3.createCategory(
        catCode: r.requiredText('Cat_Code'),
        catLv2Code: r.requiredText('Cat_Lv2_Code'),
        catLv3Code: r.requiredText('Cat_Lv3_Code'),
        catLv3Name: r.requiredText('Cat_Lv3_Name'),
      );
    },
  );

  Future<int> saveMenuItems(List<Map<String, dynamic>> rows) async {
    if (_level3Records.isEmpty) {
      _level3Records.addAll(await _level3.getCategories());
    }

    final resolvedRows = rows.map((row) {
      final resolved = Map<String, dynamic>.from(row);
      var lv2 = _SourceRow(resolved).text('Cat_Lv2_Code')?.trim();
      if (lv2 == null || lv2.isEmpty) {
        final source = _SourceRow(resolved);
        final catCode = source.text('Cat_Code')?.trim();
        final lv3 = source.text('Cat_Lv3_Code')?.trim();
        if (catCode != null &&
            catCode.isNotEmpty &&
            lv3 != null &&
            lv3.isNotEmpty) {
          for (final record in _level3Records) {
            final level3 = _SourceRow(record);
            if (level3.text('Cat_Code')?.trim() == catCode &&
                level3.text('Cat_Lv3_Code')?.trim() == lv3) {
              lv2 = level3.text('Cat_Lv2_Code')?.trim();
              if (lv2 != null && lv2.isNotEmpty) {
                resolved['Cat_Lv2_Code'] = lv2;
              }
              break;
            }
          }
        }
      }
      return resolved;
    }).toList();

    return _save(
      resolvedRows,
      _menu.getMenuItems,
      const ['Cat_Code', 'Cat_Lv2_Code', 'Cat_Lv3_Code', 'Menu_ID'],
      (r) => _menu.createMenuItem(
        catCode: r.requiredText('Cat_Code'),
        catLv2Code: r.text('Cat_Lv2_Code')?.trim() ?? '',
        catLv3Code: r.text('Cat_Lv3_Code')?.trim() ?? '',
        menuId: r.requiredText('Menu_ID'),
        menuName: r.requiredText('Menu_Name'),
        menuLongName: r.text('Menu_Long_Name'),
        menuType: r.text('Menu_Type'),
        menuPrice: r.number('Menu_Price'),
        colorCode: r.text('Color_Code'),
        taxGroupCode: r.text('Tax_Group_Code'),
        menuImage: r.text('Menu_Image'),
        menuLangId: r.text('Menu_Lang_ID'),
        menuCost: r.number('Menu_Cost'),
        displayOrderId: r.integer('Display_Order_ID'),
        deliveryPrice: r.number('Delivery_Price'),
        takeAwayPrice: r.number('TakeAway_Price'),
        dine: r.integer('Dine'),
        takeAway: r.integer('TakeAway'),
        delivery: r.integer('Delivery'),
      ),
      optionalKeyFields: const {'Cat_Lv2_Code', 'Cat_Lv3_Code'},
    );
  }

  Future<int> _save(
    List<Map<String, dynamic>> rows,
    Future<List<Map<String, dynamic>>> Function() fetchExisting,
    List<String> keyFields,
    Future<void> Function(_SourceRow row) create, {
    Set<String> optionalKeyFields = const {},
  }) async {
    if (rows.isEmpty) return 0;
    String key(_SourceRow row) => jsonEncode(
      keyFields
          .map(
            (field) => optionalKeyFields.contains(field)
                ? row.text(field)?.trim() ?? ''
                : row.requiredText(field),
          )
          .toList(),
    );
    final existing = (await fetchExisting())
        .map((row) => key(_SourceRow(row)))
        .toSet();
    var count = 0;
    for (final row in rows) {
      final source = _SourceRow(row);
      final id = key(source);
      if (!existing.contains(id)) {
        try {
          await create(source);
        } catch (error, stackTrace) {
          // Keep the original stack trace so the failing line is still visible.
          Error.throwWithStackTrace(
            Exception('Could not sync record $id: $error'),
            stackTrace,
          );
        }
        existing.add(id);
      }
      count++;
    }
    return count;
  }
}

class _SourceRow {
  _SourceRow(Map<String, dynamic> row)
    : values = {for (final entry in row.entries) _key(entry.key): entry.value};

  final Map<String, dynamic> values;

  static String _key(String value) => value
      .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
      .toLowerCase()
      .replaceAll('lvl', 'lv');

  String? text(String field) => values[_key(field)]?.toString();

  String requiredText(String field) {
    final value = text(field);
    if (value == null || value.trim().isEmpty) {
      throw FormatException('Source record is missing $field.');
    }
    return value;
  }

  num? number(String field) {
    final value = values[_key(field)];
    if (value == null || value == '') return null;
    final parsed = value is num ? value : num.tryParse(value.toString());
    if (parsed == null || !parsed.isFinite) {
      throw FormatException('$field must be a finite number.');
    }
    return parsed;
  }

  int? integer(String field) {
    final value = values[_key(field)];
    if (value is bool) return value ? 1 : 0;
    final parsed = number(field);
    if (parsed == null) return null;
    if (parsed != parsed.truncateToDouble()) {
      throw FormatException('$field must be an integer.');
    }
    return parsed.toInt();
  }
}
