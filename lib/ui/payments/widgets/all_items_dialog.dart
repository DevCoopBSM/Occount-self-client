import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../provider/payment_provider.dart';
import '../../../models/item_response.dart';
import '../../_constant/theme/devcoop_colors.dart';
import '../../_constant/theme/devcoop_text_style.dart';
import '../../_constant/util/number_format_util.dart';
import '../../_constant/component/button.dart';
import '../../../provider/auth_provider.dart';
import 'catalog_touch_keyboard.dart';

class AllItemsDialog extends StatefulWidget {
  const AllItemsDialog({Key? key}) : super(key: key);

  @override
  State<AllItemsDialog> createState() => _AllItemsDialogState();
}

class _AllItemsDialogState extends State<AllItemsDialog> {
  String _selectedCategory = '전체';
  String _searchQuery = '';
  final _searchController = TextEditingController();
  bool _showTouchKeyboard = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _updateSearch(String value) {
    final query = value.trim().toLowerCase();
    if (query != _searchQuery || _showTouchKeyboard) {
      setState(() {
        if (query != _searchQuery) _searchQuery = query;
      });
    }
  }

  void _closeTouchKeyboard() {
    FocusScope.of(context).unfocus();
    setState(() => _showTouchKeyboard = false);
  }

  void _applyTouchInput(String value) {
    _searchController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _updateSearch(value);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<PaymentProvider>(context, listen: false)
          .loadAllItems();
    });
  }

  void _addItemToCart(BuildContext context, ItemResponse item) {
    final paymentProvider =
        Provider.of<PaymentProvider>(context, listen: false);
    paymentProvider.addAllItem(context, item);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final totalAmount = authProvider.cartItems.fold<int>(
      0,
      (sum, item) => sum + (item.itemPrice * item.quantity),
    );

    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).size.height * 0.1,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green[100],
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${item.itemName} 상품이 추가되었습니다.',
                  style: DevCoopTextStyle.bold_20,
                ),
                const SizedBox(height: 8),
                Text(
                  '총 금액: ${NumberFormatUtil.convert1000Number(totalAmount)}원',
                  style: DevCoopTextStyle.bold_20,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    overlay.insert(overlayEntry);

    Future.delayed(const Duration(seconds: 2), () {
      overlayEntry.remove();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        width: MediaQuery.of(context).size.width * 0.8,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '전체 상품',
                  style: DevCoopTextStyle.bold_30.copyWith(
                    color: DevCoopColors.black,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Consumer<PaymentProvider>(
                builder: (context, paymentProvider, _) {
                  if (paymentProvider.isLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (paymentProvider.allItems.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 80,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '상품이 없습니다.',
                            style: DevCoopTextStyle.bold_20.copyWith(
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final categories = [
                    '전체',
                    ...getUniqueCategories(paymentProvider.allItems)
                  ];

                  final matchingItems = _filterItems(
                    paymentProvider.allItems,
                    _selectedCategory,
                  );

                  return Column(
                    children: [
                      SizedBox(
                        height: 50,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: categories.length,
                          itemBuilder: (context, index) {
                            return Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: FilterChip(
                                label: Text(categories[index]),
                                selected:
                                    _selectedCategory == categories[index],
                                onSelected: (selected) {
                                  setState(() {
                                    _selectedCategory = categories[index];
                                  });
                                },
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchController,
                        keyboardType: TextInputType.none,
                        onTap: () => setState(() => _showTouchKeyboard = true),
                        style: DevCoopTextStyle.medium_20,
                        decoration: InputDecoration(
                          labelText: '상품명 검색',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            tooltip: _showTouchKeyboard ? '자판 닫기' : '터치 자판',
                            icon: Icon(_showTouchKeyboard
                                ? Icons.keyboard_hide
                                : Icons.keyboard_outlined),
                            onPressed: _showTouchKeyboard
                                ? _closeTouchKeyboard
                                : () => setState(() => _showTouchKeyboard = true),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        textInputAction: TextInputAction.done,
                        onChanged: _updateSearch,
                      ),
                      const SizedBox(height: 10),
                      if (_showTouchKeyboard)
                        Flexible(
                          flex: 3,
                          child: SingleChildScrollView(
                            child: CatalogTouchKeyboard(
                              text: _searchController.text,
                              onChanged: _applyTouchInput,
                            ),
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                          key: ValueKey(_searchQuery),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount:
                              matchingItems.isEmpty ? 1 : matchingItems.length,
                          itemBuilder: (context, index) {
                            if (matchingItems.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  '검색 결과가 없습니다.',
                                  textAlign: TextAlign.center,
                                  style: DevCoopTextStyle.medium_20,
                                ),
                              );
                            }
                            final item = matchingItems[index];
                            return Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: mainTextButton(
                                color: DevCoopColors.grey,
                                text: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.itemName,
                                              style: DevCoopTextStyle.bold_20,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (item.itemCategory.isNotEmpty)
                                              Text(
                                                item.itemCategory,
                                                style: DevCoopTextStyle
                                                    .medium_20
                                                    .copyWith(
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            if (item.itemCode.isNotEmpty)
                                              Text(
                                                '바코드: ${item.itemCode}',
                                                style: DevCoopTextStyle
                                                    .medium_20
                                                    .copyWith(
                                                  color: Colors.black38,
                                                  fontSize: 14,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '${NumberFormatUtil.convert1000Number(item.itemPrice)}원',
                                        style: DevCoopTextStyle.bold_20,
                                      ),
                                    ],
                                  ),
                                ),
                                onTap: () {
                                  if (_showTouchKeyboard) _closeTouchKeyboard();
                                  _addItemToCart(context, item);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            mainTextButton(
              text: '닫기',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  List<String> getUniqueCategories(List<ItemResponse> items) {
    return items
        .where((item) => item.itemCategory.isNotEmpty)
        .map((e) => e.itemCategory)
        .toSet()
        .toList()
      ..sort();
  }

  List<ItemResponse> _filterItems(List<ItemResponse> items, String category) {
    if (category == '전체' && _searchQuery.isEmpty) return items;
    return items
        .where((item) =>
            (category == '전체' || item.itemCategory == category) &&
            (_searchQuery.isEmpty ||
                item.itemName.toLowerCase().contains(_searchQuery)))
        .toList(growable: false);
  }
}