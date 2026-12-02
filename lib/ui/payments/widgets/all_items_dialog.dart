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
  bool _keyboardOpen = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openTouchKeyboard() => setState(() => _keyboardOpen = true);

  void _closeTouchKeyboard() {
    FocusScope.of(context).unfocus();
    setState(() {
      _keyboardOpen = false;
      _searchQuery = _searchController.text.trim().toLowerCase();
    });
  }

  Widget _keyboardPanel() => Dialog(
        backgroundColor: const Color(0xFFF5F5F5),
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  autofocus: true,
                  controller: _searchController,
                  keyboardType: TextInputType.none,
                  textInputAction: TextInputAction.done,
                  style: DevCoopTextStyle.medium_20,
                  decoration: const InputDecoration(
                    labelText: '상품명 입력',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _closeTouchKeyboard(),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchController,
                  builder: (_, value, __) => CatalogTouchKeyboard(
                    text: value.text,
                    onChanged: _applyTouchInput,
                    onDone: _closeTouchKeyboard,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  void _applyTouchInput(String value) {
    _searchController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<PaymentProvider>(context, listen: false).loadAllItems();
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
    return PopScope(
      canPop: !_keyboardOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _keyboardOpen) _closeTouchKeyboard();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: _keyboardOpen,
            child: Dialog(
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
                            return const Center(
                                child: CircularProgressIndicator());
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
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      child: FilterChip(
                                        label: Text(categories[index]),
                                        selected: _selectedCategory ==
                                            categories[index],
                                        onSelected: (selected) {
                                          setState(() {
                                            _selectedCategory =
                                                categories[index];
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
                                readOnly: true,
                                showCursor: false,
                                enableInteractiveSelection: false,
                                onTap: _openTouchKeyboard,
                                style: DevCoopTextStyle.medium_20,
                                decoration: const InputDecoration(
                                  labelText: '상품명 검색',
                                  prefixIcon: Icon(Icons.search),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Expanded(
                                child: ListView.builder(
                                  key: ValueKey(_searchQuery),
                                  itemCount: matchingItems.isEmpty
                                      ? 1
                                      : matchingItems.length,
                                  itemBuilder: (context, index) {
                                    if (matchingItems.isEmpty) {
                                      return const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 16),
                                        child: Text(
                                          '검색 결과가 없습니다.',
                                          textAlign: TextAlign.center,
                                          style: DevCoopTextStyle.medium_20,
                                        ),
                                      );
                                    }
                                    final item = matchingItems[index];
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 4),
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
                                                      style: DevCoopTextStyle
                                                          .bold_20,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    if (item.itemCategory
                                                        .isNotEmpty)
                                                      Text(
                                                        item.itemCategory,
                                                        style: DevCoopTextStyle
                                                            .medium_20
                                                            .copyWith(
                                                          color: Colors.black54,
                                                        ),
                                                      ),
                                                    if (item
                                                        .itemCode.isNotEmpty)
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
            ),
          ),
          if (_keyboardOpen) ...[
            ModalBarrier(
              color: const Color(0x66181818),
              onDismiss: _closeTouchKeyboard,
              semanticsLabel: '자판 닫기',
            ),
            _keyboardPanel(),
          ],
        ],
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
