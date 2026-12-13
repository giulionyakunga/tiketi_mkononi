
// services/ticket_service.dart
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:tiketi_mkononi/models/bus_ticket.dart';

class BusTicketService {
  static Future<List<BusTicket>> fetchTickets(int userId, int routeId, {bool useDNS = true}) async {
    final uri = useDNS ? Uri.parse('${backend_url}api/bus_route_tickets/$userId/$routeId') :
    Uri.parse('${backend_url_with_fallback_ip}api/bus_route_tickets/$userId/$routeId');

    final response = await http.get(uri);
    if (response.statusCode == 200) {
      List<dynamic> dataList = jsonDecode(response.body);
      // Cache
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'cached_bus_tickets_$routeId', jsonEncode(dataList));
      return dataList.map((json) => BusTicket.fromJson(json)).toList();
    }
    throw Exception('Failed: ${response.statusCode}');
  }
}