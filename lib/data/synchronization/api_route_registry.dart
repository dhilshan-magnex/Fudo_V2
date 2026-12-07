import '../sqlserver/posprinter_server_api.dart';
import '../sqlserver/usersetup_server.dart';
import '../sqlserver/customerdisplay_server.dart';
import '../sqlserver/cashdrawer_server.dart';
import 'dart:developer' as developer;

import '../api/applicense_api.dart';
import '../api/category_api.dart';
import '../api/catlvl_api.dart';
import '../api/creditcardmast_api.dart';
import '../api/currencymast_api.dart';
import '../api/discountmast_api.dart';
import '../api/kotsetup_api.dart';
import '../api/menuitem_api.dart';
import '../api/moresizes_api.dart';
import '../api/posmast_api.dart';
import '../api/sectionmaster_api.dart';
import '../api/shopinfo_api.dart';
import '../api/sideitems_api.dart';
import '../api/staffmaster_api.dart';
import '../api/tablelayout_api.dart';
import '../api/taxgroup_api.dart';
import '../api/taxmaster_api.dart';
import '../database/db_manager.dart';
import '../sqlserver/users_server.dart';
import '../sqlserver/datasync/server_master_sync.dart';

typedef ApiSyncProgressHandler = void Function(ApiSyncProgress progress);

class ApiRouteRegistry {
  static const Duration syncTimeout = Duration(minutes: 2);

  static const int totalSyncCount = 23;

  static Future<void> syncTable(
    AppDatabase dbType,
    String tableName, {
    bool clearExistingData = false,
  }) async {
    final normalizedTableName = tableName.trim();
    if (normalizedTableName.isEmpty) {
      throw Exception('A table name is required for API sync.');
    }

    final normalizedKey = normalizedTableName
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toLowerCase();

    const serverTables = {
      'usersetup',
      'printmast',
      'printermast',
      'usergroup',
      'customerdisplay',
      'cashdrawer',
      'userfile',
    };
    if (serverTables.contains(normalizedKey) &&
        DataSourceManager.getDataSource() == DataSource.sqlite) {
      return;
    }

    switch (normalizedKey) {
      case 'usersetup':
        await UserSetupApi().syncUserSetup(
          clearExistingData: clearExistingData,
        );
        return;
      case 'printmast':
      case 'printermast':
        await PosPrinterApi().syncPrinters(
          clearExistingData: clearExistingData,
        );
        return;
      case 'usergroup':
        await UserSetupApi().syncUserGroups(
          clearExistingData: clearExistingData,
        );
        return;
      case 'customerdisplay':
        await CustomerDisplayApi().syncCustomerDisplays(
          clearExistingData: clearExistingData,
        );
        return;
      case 'cashdrawer':
        await CashDrawerApi().syncCashDrawers(
          clearExistingData: clearExistingData,
        );
        return;
      case 'userfile':
        await UsersApi().syncUsers();
        return;
      case 'kotsetup':
        await KotSetupApi().syncKotSetup(clearExistingData: clearExistingData);
        return;
      case 'applicense':
        await AppLicenseApi().syncAppLicense(
          clearExistingData: clearExistingData,
        );
        return;

      case 'categorytype':
      case 'categorylvl1':
      case 'categorylvl2':
      case 'categorylvl3':
        await CategoryApi().syncCategories(
          clearExistingData: clearExistingData,
        );
        return;

      case 'catlvl1':
      case 'catlvl2':
        await CatLvlApi().syncCatLevels(clearExistingData: clearExistingData);
        return;

      case 'creditcardmast':
        await CreditCardMastApi().syncCreditCardMast(
          clearExistingData: clearExistingData,
        );
        return;

      case 'currencymast':
        await CurrencyMastApi().syncCurrencyMast(
          clearExistingData: clearExistingData,
        );
        return;

      case 'discountmast':
        await DiscountMastApi().syncDiscountMast(
          clearExistingData: clearExistingData,
        );
        return;

      case 'menuitem':
      case 'menuitems':
        await MenuItemApi().syncMenuItems(clearExistingData: clearExistingData);
        return;

      case 'moresizes':
        await MoreSizesApi().syncMoreSizes(
          clearExistingData: clearExistingData,
        );
        return;

      case 'posmast':
        await PosMastApi().syncPosMast(clearExistingData: clearExistingData);
        return;

      case 'sectionmaster':
        await SectionMasterApi().syncSectionMaster(
          clearExistingData: clearExistingData,
        );
        return;

      case 'shopinfo':
        await ShopInfoApi().syncShopInfo(clearExistingData: clearExistingData);
        return;

      case 'sideitems':
        await SideItemsApi().syncSideItems(
          clearExistingData: clearExistingData,
        );
        return;

      case 'staffmaster':
        await StaffMasterApi().syncStaffMaster(
          clearExistingData: clearExistingData,
        );
        return;

      case 'tablelayout':
        await TableLayoutApi().syncTableLayout(
          clearExistingData: clearExistingData,
        );
        return;

      case 'taxgroup':
        await TaxGroupApi().syncTaxGroup(clearExistingData: clearExistingData);
        return;

      case 'taxmaster':
      case 'taxmast':
        await TaxMasterApi().syncTaxMaster(
          clearExistingData: clearExistingData,
        );
        return;

      default:
        throw Exception(
          'No API route is registered for table "$tableName" in database "$dbType".',
        );
    }
  }

  static Future<ApiSyncResult> syncAll({
    ApiSyncProgressHandler? onProgress,
    bool clearExistingData = false,
  }) async {
    final syncServerData = DataSourceManager.getDataSource() == DataSource.api;
    final syncCount = syncServerData ? totalSyncCount : totalSyncCount - 6;
    var completedCount = 0;
    var currentTable = 'Data Sync';

    Future<void> reportProgress(
      String tableName, {
      bool isCompleted = false,
    }) async {
      currentTable = tableName;
      onProgress?.call(
        ApiSyncProgress(
          completedCount: completedCount,
          totalCount: syncCount,
          tableName: tableName,
          isCompleted: isCompleted,
        ),
      );
    }

    try {
      final masterSync = ServerMasterSync();

      // APP LICENSE
      await reportProgress('App License');

      final appLicenseResult = await AppLicenseApi()
          .syncAppLicense(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('App License');

      // CATEGORIES
      await reportProgress('Categories');

      final categoryResult = await CategoryApi()
          .syncCategories(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Categories');

      // CATEGORY LEVELS

      await reportProgress('Category Levels');

      final catLvlResult = await CatLvlApi()
          .syncCatLevels(clearExistingData: false)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Category Levels');

      // CREDIT CARD MAST

      await reportProgress('Credit Cards');

      final creditCardResult = await CreditCardMastApi()
          .syncCreditCardMast(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Credit Cards');

      // CURRENCY MAST

      await reportProgress('Currencies');

      final currencyResult = await CurrencyMastApi()
          .syncCurrencyMast(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Currencies');

      // DISCOUNT MAST

      await reportProgress('Discounts');

      final discountResult = await DiscountMastApi()
          .syncDiscountMast(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Discounts');

      // KOT SETUP

      await reportProgress('KOT Setup');

      final kotSetupResult = await KotSetupApi()
          .syncKotSetup(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('KOT Setup');

      // MENU ITEMS

      await reportProgress('Menu Items');

      final menuItemResult = await MenuItemApi()
          .syncMenuItems(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Menu Items');

      // MORE SIZES

      await reportProgress('More Sizes');

      final moreSizesResult = await MoreSizesApi()
          .syncMoreSizes(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('More Sizes');

      // POS MAST

      await reportProgress('POS Master');

      final posMastResult = await PosMastApi()
          .syncPosMast(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('POS Master');

      // SECTION MASTER

      var usersResult = 0;
      var userGroupsResult = 0;
      var userSetupResult = 0;
      var printersResult = 0;
      var customerDisplaysResult = 0;
      var cashDrawersResult = 0;
      if (syncServerData) {
        await reportProgress('Users');
        usersResult = await UsersApi().syncUsers().timeout(syncTimeout);
        completedCount++;
        await reportProgress('Users');
        await reportProgress('User Groups');
        userGroupsResult = await UserSetupApi()
            .syncUserGroups(clearExistingData: clearExistingData)
            .timeout(syncTimeout);
        completedCount++;
        await reportProgress('User Groups');
        await reportProgress('User Setup');
        userSetupResult = await UserSetupApi()
            .syncUserSetup(clearExistingData: clearExistingData)
            .timeout(syncTimeout);
        completedCount++;
        await reportProgress('User Setup');
        await reportProgress('Printers');
        printersResult = await PosPrinterApi()
            .syncPrinters(clearExistingData: clearExistingData)
            .timeout(syncTimeout);
        completedCount++;
        await reportProgress('Printers');
        await reportProgress('Customer Displays');
        customerDisplaysResult = await CustomerDisplayApi()
            .syncCustomerDisplays(clearExistingData: clearExistingData)
            .timeout(syncTimeout);
        completedCount++;
        await reportProgress('Customer Displays');
        await reportProgress('Cash Drawers');
        cashDrawersResult = await CashDrawerApi()
            .syncCashDrawers(clearExistingData: clearExistingData)
            .timeout(syncTimeout);
        completedCount++;
        await reportProgress('Cash Drawers');
      }

      await reportProgress('Sections');

      final sectionResult = await SectionMasterApi()
          .syncSectionMaster(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Sections');

      // SHOP INFO

      await reportProgress('Shop Information');

      final shopInfoResult = await ShopInfoApi()
          .syncShopInfo(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Shop Information');

      // SIDE ITEMS

      await reportProgress('Side Items');

      final sideItemsResult = await SideItemsApi()
          .syncSideItems(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Side Items');

      // STAFF MASTER

      await reportProgress('Staff Master');

      final staffMasterResult = await StaffMasterApi()
          .syncStaffMaster(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Staff Master');

      // TABLE LAYOUT

      await reportProgress('Table Layout');

      final tableLayoutResult = await TableLayoutApi()
          .syncTableLayout(clearExistingData: clearExistingData)
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Table Layout');

      // TAX GROUP

      await reportProgress('Tax Groups');

      final taxGroupResult = await TaxGroupApi()
          .syncTaxGroup(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Tax Groups');

      // TAX MASTER

      await reportProgress('Tax Master');

      final taxMasterResult = await TaxMasterApi()
          .syncTaxMaster(
            clearExistingData: clearExistingData,
            serverSync: masterSync,
          )
          .timeout(syncTimeout);

      completedCount++;

      await reportProgress('Tax Master', isCompleted: true);

      return ApiSyncResult(
        appLicense: appLicenseResult,
        categories: categoryResult,
        catLevels: catLvlResult,
        creditCards: creditCardResult,
        currencies: currencyResult,
        discounts: discountResult,
        menuItems: menuItemResult,
        moreSizes: moreSizesResult,
        posMast: posMastResult,
        users: usersResult,
        userSetup: userSetupResult,
        printers: printersResult,
        userGroups: userGroupsResult,
        customerDisplays: customerDisplaysResult,
        cashDrawers: cashDrawersResult,
        kotSetup: kotSetupResult,
        staffMaster: staffMasterResult,
        sections: sectionResult,
        shopInfo: shopInfoResult,
        sideItems: sideItemsResult,
        tableLayout: tableLayoutResult,
        taxGroups: taxGroupResult,
        taxMaster: taxMasterResult,
      );
    } catch (error, stackTrace) {
      developer.log(
        'Data synchronization failed. Error code: SYNC-001',
        name: 'fudo_v2.data_sync',
        error: error,
        stackTrace: stackTrace,
      );
      Error.throwWithStackTrace(
        ApiSyncException(tableName: currentTable, cause: error),
        stackTrace,
      );
    }
  }
}

class ApiSyncException implements Exception {
  const ApiSyncException({required this.tableName, required this.cause});

  final String tableName;
  final Object cause;

  @override
  String toString() => 'SYNC-001: $tableName synchronization failed. $cause';
}

class ApiSyncProgress {
  const ApiSyncProgress({
    required this.completedCount,
    required this.totalCount,
    required this.tableName,
    required this.isCompleted,
  });

  final int completedCount;
  final int totalCount;
  final String tableName;
  final bool isCompleted;

  double get value {
    if (totalCount == 0) {
      return 0;
    }

    return completedCount / totalCount;
  }

  String get displayName => tableName;
}

class ApiSyncResult {
  const ApiSyncResult({
    required this.appLicense,
    required this.categories,
    required this.catLevels,
    required this.creditCards,
    required this.currencies,
    required this.discounts,
    required this.menuItems,
    required this.moreSizes,
    required this.posMast,
    required this.users,
    required this.userSetup,
    required this.printers,
    required this.userGroups,
    required this.customerDisplays,
    required this.cashDrawers,
    required this.kotSetup,
    required this.staffMaster,
    required this.sections,
    required this.shopInfo,
    required this.sideItems,
    required this.tableLayout,
    required this.taxGroups,
    required this.taxMaster,
  });

  final AppLicenseSyncResult appLicense;
  final CategorySyncResult categories;
  final CatLvlSyncResult catLevels;
  final CreditCardMastSyncResult creditCards;
  final CurrencyMastSyncResult currencies;
  final DiscountMastSyncResult discounts;
  final MenuItemSyncResult menuItems;
  final MoreSizesSyncResult moreSizes;
  final PosMastSyncResult posMast;
  final int users;
  final int userSetup;
  final int printers;
  final int userGroups;
  final int customerDisplays;
  final int cashDrawers;
  final KotSetupSyncResult kotSetup;
  final StaffMasterSyncResult staffMaster;
  final SectionMasterSyncResult sections;
  final ShopInfoSyncResult shopInfo;
  final SideItemsSyncResult sideItems;
  final TableLayoutSyncResult tableLayout;
  final TaxGroupSyncResult taxGroups;
  final TaxMasterSyncResult taxMaster;
}
