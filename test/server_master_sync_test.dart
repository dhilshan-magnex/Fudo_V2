import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fudo_v2/data/api/category_api.dart';
import 'package:fudo_v2/data/api/menuitem_api.dart';
import 'package:fudo_v2/data/sqlserver/datasync/server_master_sync.dart';

void main() {
  test('menu sync derives blank level 2 codes from level 3 records', () async {
    final stored = <Map<String, dynamic>>[];
    final level3 = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        final row = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        if (request.url.path.contains('category-lvl3')) {
          level3.add(row);
        } else {
          expect(row['Cat_Lv2_Code'], 'DRINKS');
          expect(row['Cat_Lv3_Code'], 'SODA');
          stored.add(row);
        }
        return http.Response('', 201);
      }
      if (request.url.path.contains('category-lvl3')) {
        return http.Response(jsonEncode({'data': level3}), 200);
      }
      return http.Response(jsonEncode({'data': stored}), 200);
    });
    addTearDown(client.close);
    final server = ServerMasterSync(
      client: client,
      baseUrl: 'http://server.test',
    );
    expect(
      await server.saveLevel3([
        {
          'Cat_Code': 'FOOD',
          'Cat_Lv2_Code': 'DRINKS',
          'Cat_Lv3_Code': 'SODA',
          'Cat_Lv3_Name': 'Soda',
        },
      ]),
      1,
    );
    final row = {
      'Cat_Code': 'FOOD',
      'Cat_Lv2_Code': '',
      'Cat_Lv3_Code': 'SODA',
      'Menu_ID': 'SODA01',
      'Menu_Name': 'Cola',
    };
    expect(await server.saveMenuItems([row]), 1);
    expect(await server.saveMenuItems([row]), 1);
    expect(stored, hasLength(1));
  });

  test('type 2 downloads and saves parents before children without SQLite; '
      'retries retain existing records', () async {
    final sources = {
      '/one': {'cat_code': 'FOOD', 'cat_name': 'Food'},
      '/two': {
        'cat_code': 'FOOD',
        'cat_lvl2_code': 'DRINKS',
        'cat_lvl2_name': 'Drinks',
        'display_order_id': '1',
      },
      '/three': {
        'cat_code': 'FOOD',
        'cat_lv2_code': 'DRINKS',
        'cat_lv3_code': 'SODA',
        'cat_lv3_name': 'Soda',
      },
      '/menu': {
        'cat_code': 'FOOD',
        'cat_lv2_code': 'DRINKS',
        'cat_lv3_code': 'SODA',
        'menu_id': 'SODA01',
        'menu_name': 'Cola',
        'menu_price': '2.5',
        'dine': true,
      },
    };
    final stored = <String, List<dynamic>>{};
    final posts = <String>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.url.host == 'source.test') {
        return http.Response(
          jsonEncode({
            'data': [sources[path]],
          }),
          200,
        );
      }
      if (request.method == 'POST') {
        posts.add(path);
        stored.putIfAbsent(path, () => []).add(jsonDecode(request.body));
        return http.Response('', 201);
      }
      expect(request.method, 'GET');
      return http.Response(jsonEncode({'data': stored[path] ?? []}), 200);
    });
    addTearDown(client.close);
    final server = ServerMasterSync(
      client: client,
      baseUrl: 'http://server.test',
    );
    for (var attempt = 0; attempt < 2; attempt++) {
      final categories = await CategoryApi(client: client).syncCategories(
        categoryLvl1Url: 'http://source.test/one',
        categoryLvl2Url: 'http://source.test/two',
        categoryLvl3Url: 'http://source.test/three',
        clientType: '2',
        serverSync: server,
        clearExistingData: true,
      );
      expect(categories.total, 3);
      final menu = await MenuItemApi(client: client).syncMenuItems(
        apiUrl: 'http://source.test/menu',
        clientType: '2',
        serverSync: server,
        clearExistingData: true,
      );
      expect(menu.savedCount, 1);
    }
    expect(posts, [
      '/api/category-lvl1',
      '/api/category-lvl2',
      '/api/category-lvl3',
      '/api/menu-items',
    ]);
    expect(stored['/api/menu-items']!.single['Menu_Price'], 2.5);
    expect(stored['/api/menu-items']!.single['Dine'], 1);
    expect(stored['/api/category-lvl2']!.single['Display_Order_ID'], 1);
  });

  test(
    'composite keys distinguish identical child codes in different parents',
    () async {
      var posts = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          expect(jsonDecode(request.body)['Cat_Code'], 'OTHER');
          return http.Response('{"success":true}', 200);
        }
        return http.Response(
          '{"data":[{"Cat_Code":"FOOD","Cat_Lv2_Code":"DRINKS"}]}',
          200,
        );
      });
      addTearDown(client.close);
      final server = ServerMasterSync(
        client: client,
        baseUrl: 'http://server.test',
      );
      final row = {
        'Cat_Code': 'OTHER',
        'Cat_Lv2_Code': 'DRINKS',
        'Cat_Lv2_Name': 'Drinks',
      };
      expect(await server.saveLevel2([row, row]), 2);
      expect(posts, 1);
    },
  );

  test('failed server writes propagate instead of reporting success', () async {
    final client = MockClient(
      (request) async => request.method == 'GET'
          ? http.Response('{"data":[]}', 200)
          : http.Response('{"message":"Write failed"}', 500),
    );
    addTearDown(client.close);
    final server = ServerMasterSync(
      client: client,
      baseUrl: 'http://server.test',
    );
    await expectLater(
      server.saveLevel1([
        {'Cat_Code': 'FOOD', 'Cat_Name': 'Food'},
      ]),
      throwsA(predicate((error) => error.toString().contains('Write failed'))),
    );
  });
}
