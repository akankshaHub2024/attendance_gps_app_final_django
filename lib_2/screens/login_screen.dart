import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'dashboard_screen.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';

// Formal theme constants
const kPrimary = Color(0xFF2C3E50); // dark grey-blue
const kPrimaryDark = Color(0xFF1A252F); // deeper tone
const kBg = Color(0xFFF9FAFB); // light grey background

const String baseUrl = "http://75.119.156.21:8001/auth";

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final FocusNode passwordFocusNode = FocusNode();

  bool isLoading = false;

  Future<void> login() async {
    String empcode = usernameController.text.trim();
    String password = passwordController.text.trim();

    if (empcode.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter Empcode and Password")),
      );
      return;
    }

    setState(() => isLoading = true);

    var url = Uri.parse("$baseUrl/login/");

    try {
      var response = await http
          .post(
            url,
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"username": empcode, "password": password}),
          )
          .timeout(const Duration(seconds: 10));
      var data = jsonDecode(response.body);

      if (data["status"] == "success") {
        String empname = data["data"]["empname"];

        // ✅ Navigate immediately - don't wait for GPS/address/location save
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => DashboardScreen(
              empcode: empcode,
              latitude: 0.0,
              longitude: 0.0,
              empname: empname,
            ),
          ),
        );

        // ✅ Fetch location & send to server in background (non-blocking)
        _updateLocationInBackground(empcode);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(data["message"])));
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Login failed: $e")));
    } finally {
      setState(() => isLoading = false);
    }
  }

  /// Runs after navigation - doesn't block the login flow
  Future<void> _updateLocationInBackground(String empcode) async {
    try {
      print("GPS fetch started: ${DateTime.now()}");
      Position position = await _determinePosition();
      print(
        "GPS done: ${DateTime.now()} -> ${position.latitude}, ${position.longitude}",
      );

      // ✅ Skip sending if GPS failed (fallback 0,0)
      if (position.latitude == 0.0 && position.longitude == 0.0) {
        print("Skipping save_location: GPS unavailable");
        return;
      }

      final addressData = await _getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );
      print("Address done: ${DateTime.now()}");

      await _sendLocationToServer(
        empcode: empcode,
        latitude: position.latitude,
        longitude: position.longitude,
        address: addressData['address']!,
        area: addressData['area']!,
        city: addressData['city']!,
        pincode: addressData['pincode']!,
        country: addressData['country']!,
      );
      print("Location sent: ${DateTime.now()}");
    } catch (e) {
      print("Background location update failed: $e");
    }
  }

  Future<Position> _determinePosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    print("Location service enabled: $serviceEnabled");

    LocationPermission permission = await Geolocator.checkPermission();
    print("Permission status: $permission");

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      print("After request: $permission");
    }

    if (permission == LocationPermission.deniedForever ||
        permission == LocationPermission.denied) {
      throw 'Location permission denied';
    }

    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    ).timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        print("GPS TIMEOUT - using fallback 0,0");
        return Position(
          latitude: 0.0,
          longitude: 0.0,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          heading: 0,
          speed: 0,
          speedAccuracy: 0,
          altitudeAccuracy: 0,
          headingAccuracy: 0,
        );
      },
    );
  }

  Future<Map<String, String>> _getAddressFromCoordinates(
    double lat,
    double lon,
  ) async {
    final apiUrl =
        "https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lon&format=json&addressdetails=1";

    try {
      final response = await http
          .get(Uri.parse(apiUrl), headers: {'User-Agent': 'FlutterApp/1.0'})
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final addr = data['address'];
        return {
          'address': addr['road'] ?? 'Not available',
          'area': addr['suburb'] ?? 'Not available',
          'city':
              addr['city'] ??
              addr['town'] ??
              addr['village'] ??
              'Not available',
          'pincode': addr['postcode'] ?? 'Not available',
          'country': addr['country'] ?? 'Not available',
        };
      }
    } catch (e) {
      print("Address fetch failed: $e");
    }

    return {
      'address': 'Not available',
      'area': 'Not available',
      'city': 'Not available',
      'pincode': 'Not available',
      'country': 'Not available',
    };
  }

  Future<void> _sendLocationToServer({
    required String empcode,
    required double latitude,
    required double longitude,
    required String address,
    required String area,
    required String city,
    required String pincode,
    required String country,
  }) async {
    final url = Uri.parse("$baseUrl/save_location/");

    try {
      await http
          .post(
            url,
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "empcode": empcode,
              "latitude": latitude.toString(),
              "longitude": longitude.toString(),
              "address": address,
              "area": area,
              "city": city,
              "pincode": pincode,
              "country": country,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      print("Save location failed: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE3F8FE), // light neutral background
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white, // formal white card
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                /// LOGO
                SvgPicture.asset(
                  'assets/images/medha_logo.svg',
                  height: 40,
                  color: const Color(0xFFE72229), // brand red
                ),

                const SizedBox(height: 15),

                /// TITLE
                Text(
                  "Medha Online Services",
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFE72229),
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 30),

                // FORM
                Column(
                  children: [
                    TextField(
                      controller: usernameController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        labelText: "Empcode",
                        labelStyle: const TextStyle(fontSize: 12),
                        prefixIcon: const Icon(Icons.person),
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (value) {
                        if (value.length == 6) {
                          FocusScope.of(
                            context,
                          ).requestFocus(passwordFocusNode);
                        }
                      },
                    ),

                    const SizedBox(height: 20),

                    TextField(
                      controller: passwordController,
                      focusNode: passwordFocusNode,
                      obscureText: true,
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        labelText: "Password",
                        labelStyle: const TextStyle(fontSize: 12),
                        prefixIcon: const Icon(Icons.lock),
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),

                    const SizedBox(height: 25),

                    SizedBox(
                      width: double.infinity,
                      height: 45,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color.fromARGB(
                            255,
                            32,
                            126,
                            219,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                "LOGIN",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                const Text(
                  "Medha Servo Drives Pvt Ltd.",
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
