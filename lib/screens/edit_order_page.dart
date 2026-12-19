// lib/screens/edit_order_page.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:tiketi_mkononi/l10n/app_localizations.dart';
import 'package:tiketi_mkononi/models/order.dart';
import 'package:tiketi_mkononi/models/product.dart';

/// Opens with the order's current data. On save the changes are POSTed to /edit_order
/// and the page pops with `true` so the orders list can refresh.
class EditOrderPage extends StatefulWidget {
  final Order order;
  final int userId;
  final int shopId;
  final String token;

  const EditOrderPage({
    super.key,
    required this.order,
    required this.userId,
    required this.shopId,
    required this.token,
  });

  @override
  State<EditOrderPage> createState() => _EditOrderPageState();
}

/// One editable row of the order
class _EditLine {
  final int id; // 0 = a row added while editing
  String name;
  double price;
  int quantity;
  final Key key = UniqueKey();
  final TextEditingController priceController;

  _EditLine({required this.id, required this.name, required this.price, required this.quantity})
      : priceController = TextEditingController(text: _fmtPrice(price));
}

String _fmtPrice(double p) => p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toString();

class _EditOrderPageState extends State<EditOrderPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController =
      TextEditingController(text: widget.order.customerName);
  late final TextEditingController _phoneController =
      TextEditingController(text: widget.order.customerPhoneNumber);
  late bool _isPaid = widget.order.paymentStatus;

  final List<_EditLine> _lines = [];
  List<Product> _products = [];
  bool _isSaving = false;

  double get _total => _lines.fold(0.0, (sum, l) => sum + l.price * l.quantity);

  @override
  void initState() {
    super.initState();
    for (final item in widget.order.orderItems) {
      _lines.add(_EditLine(
        id: item.id,
        name: item.name,
        price: item.price.toDouble(),
        quantity: item.quantity.toInt(),
      ));
    }
    if (_lines.isEmpty) _addLine();
    _loadProducts();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    for (final l in _lines) {
      l.priceController.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- data

  Future<void> _loadProducts({bool useDNS = true}) async {
    final Uri uri = useDNS
        ? Uri.parse('${backend_url}api/shop_products/${widget.shopId}')
        : Uri.parse('${backend_url_with_fallback_ip}shop_products/${widget.shopId}');

    try {
      final response = await http.get(uri, headers: {
        'Authorization': 'Bearer ${widget.token}',
        'Content-Type': 'application/json',
      });
      if (response.statusCode == 200 && mounted) {
        final List<dynamic> jsonList = jsonDecode(response.body);
        setState(() => _products = jsonList.map((j) => Product.fromJson(j)).toList());
      }
    } on SocketException catch (e) {
      if (e.osError != null &&
          (e.osError!.errorCode == 11001 || e.osError!.errorCode == 7) &&
          useDNS) {
        await _loadProducts(useDNS: false);
      }
    } catch (e) {
      debugPrint('Error loading products: $e');
    }
  }

  void _addLine() {
    setState(() => _lines.add(_EditLine(id: 0, name: '', price: 0, quantity: 1)));
  }

  void _removeLine(int index) {
    final removed = _lines.removeAt(index);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.priceController.dispose());
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _validateLines() {
    final l10n = AppLocalizations.of(context)!;

    if (_lines.isEmpty) {
      _snack(l10n.pleaseAddAtLeastOneItem);
      return false;
    }

    for (var i = 0; i < _lines.length; i++) {
      final line = _lines[i];

      if (line.name.trim().isEmpty) {
        _snack(l10n.pleaseEnterItemName);
        return false;
      }
      if (line.price <= 0) {
        _snack(l10n.itemPriceGreaterThanZero);
        return false;
      }
      if (line.quantity <= 0) {
        _snack(l10n.itemQuantityGreaterThanZero);
        return false;
      }
      if (line.name.length > 100) {
        _snack('Item names must be 100 characters or less');
        return false;
      }
      for (var j = i + 1; j < _lines.length; j++) {
        if (line.name.trim() == _lines[j].name.trim()) {
          _snack(l10n.itemNamesShouldBeDifferent);
          return false;
        }
      }
    }
    return true;
  }

  // ---------------------------------------------------------------- save

  Future<void> _save({bool useDNS = true}) async {
    if (!_formKey.currentState!.validate()) return;
    if (!_validateLines()) return;

    final Map<String, dynamic> requestBody = {
      'id': widget.order.id,
      'order_id': widget.order.orderId,
      'user_id': widget.userId,
      'shop_id': widget.shopId,
      'customer_name': _nameController.text.trim(),
      'customer_phone_number': _phoneController.text.trim(),
      'date': widget.order.date, // keep the original order date
      'payment_status': _isPaid,
      'order_items': _lines
          .map((l) => {
                'id': l.id,
                'name': l.name.trim(),
                'price': l.price,
                'quantity': l.quantity,
              })
          .toList(),
      'total_price': _total,
    };

    try {
      setState(() => _isSaving = true);

      final Uri uri = useDNS
          ? Uri.parse('${backend_url}api/edit_order')
          : Uri.parse('${backend_url_with_fallback_ip}edit_order');

      final response = await http.post(
        uri,
        headers: {
          'Authorization': 'Bearer ${widget.token}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        String message = 'Order updated successfully!';
        try {
          message = (jsonDecode(response.body)['message'] ?? message).toString();
        } catch (_) {}
        _snack(message);
        Navigator.pop(context, true); // tells the orders page to refresh
      } else if (response.statusCode == 401) {
        _snack('Session expired. Please sign in again.');
      } else {
        _snack('Request failed: ${response.statusCode}');
      }
    } on SocketException catch (e) {
      if (e.osError != null &&
          (e.osError!.errorCode == 11001 || e.osError!.errorCode == 7) &&
          useDNS) {
        await _save(useDNS: false);
        return;
      }
      _snack('Network error. Please check your internet connection.');
    } catch (e) {
      debugPrint('Error saving order: $e');
      _snack('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ---------------------------------------------------------------- UI

  InputDecoration _decoration(String label, {String? prefixText, IconData? prefixIcon}) {
    return InputDecoration(
      labelText: label,
      prefixText: prefixText,
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: Colors.grey[600]) : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[400]!),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[400]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.teal[800]!, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey[200],
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    );
  }

  Widget _buildPaymentToggle() {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(l10n.paymentStatus, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Row(
          children: [
            Text(_isPaid ? l10n.paid : l10n.notPaid, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 8),
            Switch(
              value: _isPaid,
              onChanged: (v) => setState(() => _isPaid = v),
              activeColor: Colors.teal[800],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProductField(_EditLine line) {
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) => Autocomplete<Product>(
        key: line.key,
        displayStringForOption: (p) => '${p.brand} ${p.name}',
        initialValue: TextEditingValue(text: line.name),
        optionsBuilder: (value) {
          if (value.text.isEmpty) return _products;
          return _products.where((p) =>
              ('${p.brand} ${p.name}').toLowerCase().contains(value.text.toLowerCase()));
        },
        onSelected: (p) {
          final duplicate = _lines.any((o) => o != line && o.name.trim() == p.name.trim());
          if (duplicate) {
            _snack(l10n.youHaveAlreadySelectedThisItem(p.name));
            return;
          }
          setState(() {
            line.name = p.name;
            line.price = p.price;
            line.priceController.text = _fmtPrice(p.price);
          });
          FocusManager.instance.primaryFocus?.unfocus();
        },
        fieldViewBuilder: (context, controller, focusNode, onSubmit) {
          return TextFormField(
            controller: controller,
            focusNode: focusNode,
            textCapitalization: TextCapitalization.characters,
            decoration: _decoration(l10n.productName, prefixIcon: Icons.inventory),
            onChanged: (value) {
              final match = _products.where((p) => p.name.toLowerCase() == value.trim().toLowerCase());
              setState(() {
                if (match.isNotEmpty) {
                  line.name = match.first.name;
                  line.price = match.first.price;
                  line.priceController.text = _fmtPrice(match.first.price);
                } else {
                  line.name = value.toUpperCase();
                }
              });
            },
            validator: (value) =>
                (value == null || value.trim().isEmpty) ? l10n.pleaseEnterProductName : null,
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: 220,
                  minWidth: constraints.maxWidth,
                  maxWidth: constraints.maxWidth,
                ),
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final o = options.elementAt(i);
                    return ListTile(
                      dense: true,
                      title: Text(
                        o.price > 0
                            ? '${o.brand} ${o.name} ${o.unit} - TSH ${NumberFormat('#,##0').format(o.price)}'
                            : '${o.brand} ${o.name} ${o.unit}',
                      ),
                      onTap: () => onSelected(o),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLineCard(int index) {
    final line = _lines[index];
    final l10n = AppLocalizations.of(context)!;

    return Card(
      key: ValueKey(line.key),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _buildProductField(line),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.priceController,
                    decoration: _decoration(l10n.price, prefixText: 'TSH '),
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 14),
                    onChanged: (v) => setState(() => line.price = double.tryParse(v) ?? 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QtyControl(
                    quantity: line.quantity,
                    onChanged: (q) => setState(() => line.quantity = q),
                  ),
                ),
              ],
            ),
            if (_lines.length > 1)
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _removeLine(index),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit Order',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white)),
            Text('Order #${widget.order.orderId}',
                style: const TextStyle(fontSize: 12, color: Colors.white)),
          ],
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPaymentToggle(),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _nameController,
                        maxLength: 100,
                        decoration: _decoration(l10n.customerName, prefixIcon: Icons.person),
                        style: const TextStyle(fontSize: 16),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return l10n.pleaseEnterCustomerName;
                          if (v.length > 100) return l10n.customerNameMaxLength;
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _phoneController,
                        maxLength: 15,
                        keyboardType: TextInputType.number,
                        decoration: _decoration(l10n.customerPhoneNumber, prefixIcon: Icons.phone),
                        style: const TextStyle(fontSize: 16),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return l10n.pleaseEnterCustomerPhone;
                          if (v.length > 15) return l10n.phoneMaxLength;
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(l10n.orderItems,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade100,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              "TZS${NumberFormat('#,##0.00').format(_total)}",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: Colors.teal.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...List.generate(_lines.length, _buildLineCard),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton.icon(
                          onPressed: _addLine,
                          icon: const Icon(Icons.add),
                          label: Text(l10n.addItem),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: Colors.teal[800],
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                )
                              : const Text('Save Changes',
                                  style: TextStyle(fontSize: 18, color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// - [ 5 ] +  : buttons or type the number
class _QtyControl extends StatefulWidget {
  final int quantity;
  final ValueChanged<int> onChanged;

  const _QtyControl({required this.quantity, required this.onChanged});

  @override
  State<_QtyControl> createState() => _QtyControlState();
}

class _QtyControlState extends State<_QtyControl> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.quantity.toString());
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _controller.text = widget.quantity.toString(); // empty/0 -> last valid
    });
  }

  @override
  void didUpdateWidget(covariant _QtyControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = widget.quantity.toString();
    if (widget.quantity != oldWidget.quantity && _controller.text != text) {
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).primaryColor;

    return Container(
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
              onTap: () {
                if (widget.quantity > 1) widget.onChanged(widget.quantity - 1);
              },
              child: Icon(Icons.remove, size: 20, color: widget.quantity > 1 ? color : Colors.grey),
            ),
          ),
          Container(
            width: 40,
            decoration: BoxDecoration(
              border: Border.symmetric(horizontal: BorderSide(color: color.withOpacity(0.3))),
            ),
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (v) {
                final n = int.tryParse(v);
                if (n != null && n >= 1) widget.onChanged(n);
              },
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
              onTap: () => widget.onChanged(widget.quantity + 1),
              child: Icon(Icons.add, size: 20, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
