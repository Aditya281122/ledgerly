import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // HapticFeedback
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final List<Map<String, dynamic>> cart = [];
  final AudioPlayer _beepPlayer = AudioPlayer()
    ..setReleaseMode(ReleaseMode.stop);

  // simple throttle to avoid duplicate triggers
  String? _lastCode;
  DateTime _lastTime = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _throttle = const Duration(milliseconds: 800);

  Future<void> _beep() async {
    try {
      await _beepPlayer.play(AssetSource('sounds/beep.mp3'));
    } catch (_) {
      /* ignore sound errors */
    }
  }

  Future<Map<String, dynamic>?> _fetchProduct(String barcode) async {
    try {
      // Android emulator: 10.0.2.2 ; physical device over LAN: use your PC IP
      final url = Uri.parse(
        "http://10.60.196.146:8000/api/v1/product/$barcode",
      );
      print("🔍 DEBUG: Attempting to fetch product from URL: $url");

      final resp = await http
          .get(url)
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              print("⏰ DEBUG: Request timed out after 8 seconds");
              throw TimeoutException('Request timed out');
            },
          );

      print("📡 DEBUG: Response status code: ${resp.statusCode}");
      print("📋 DEBUG: Response headers: ${resp.headers}");
      print("📦 DEBUG: Response body: ${resp.body}");

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        debugPrint("Successfully decoded product: $decoded");
        return decoded;
      } else {
        debugPrint("Server returned error status: ${resp.statusCode}");
        return null;
      }
    } catch (e, stackTrace) {
      print("❌ ERROR: Error fetching product: $e");
      print("📍 DEBUG: Stack trace:\n$stackTrace");
      print("🔢 DEBUG: Attempted barcode: $barcode");
      print("⏱️ DEBUG: Current timestamp: ${DateTime.now()}");
    }
    return null;
  }

  void _addToCart(Map<String, dynamic> product) {
    final idx = cart.indexWhere((p) => p["barcode"] == product["barcode"]);
    if (idx >= 0) {
      cart[idx]["count"] = (cart[idx]["count"] as int) + 1;
    } else {
      product["count"] = 1;
      cart.add(product);
    }
    setState(() {});
  }

  Future<void> _handleScan(String code) async {
    // throttle + ignore immediate duplicates
    final now = DateTime.now();
    if (_lastCode == code && now.difference(_lastTime) < _throttle) return;
    _lastCode = code;
    _lastTime = now;

    final product = await _fetchProduct(code);
    if (product != null) {
      _addToCart(product);
      await HapticFeedback.selectionClick(); // built-in haptic
      await _beep(); // optional beep
    } else {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text("Product not found")));
      }
      await HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _beepPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Cart")),
      body: Column(
        children: [
          // Scanner viewport
          SizedBox(
            height: 260,
            child: MobileScanner(
              controller: MobileScannerController(
                detectionSpeed: DetectionSpeed.noDuplicates,
                facing: CameraFacing.back,
              ),
              onDetect: (BarcodeCapture capture) {
                if (capture.barcodes.isEmpty) return;
                final code = capture.barcodes.first.rawValue;
                if (code == null || code.isEmpty) return;
                _handleScan(code);
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: cart.isEmpty
                ? const Center(child: Text("Cart is empty. Scan products!"))
                : ListView.builder(
                    itemCount: cart.length,
                    itemBuilder: (_, i) {
                      final item = cart[i];
                      return ListTile(
                        leading:
                            (item["image_url"] as String?)?.isNotEmpty == true
                            ? Image.network(
                                item["image_url"],
                                height: 44,
                                width: 44,
                                fit: BoxFit.cover,
                              )
                            : const Icon(Icons.image_not_supported),
                        title: Text(item["name"] ?? "Unknown"),
                        subtitle: Text(
                          "${item["brand"] ?? ""} • ${item["quantity"] ?? ""}"
                              .trim(),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove),
                              onPressed: () {
                                final c = (item["count"] as int);
                                if (c > 1) {
                                  item["count"] = c - 1;
                                } else {
                                  cart.removeAt(i);
                                }
                                setState(() {});
                              },
                            ),
                            Text("x${item["count"]}"),
                            IconButton(
                              icon: const Icon(Icons.add),
                              onPressed: () {
                                item["count"] = (item["count"] as int) + 1;
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          // TODO: POST to /api/v1/cart/save
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text("Cart saved (stub)")));
          }
          await HapticFeedback.mediumImpact();
        },
        label: const Text("Save Cart"),
        icon: const Icon(Icons.save),
      ),
    );
  }
}
