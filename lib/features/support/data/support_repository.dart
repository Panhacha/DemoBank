import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupportTicketModel {
  const SupportTicketModel({
    required this.id,
    required this.ticketNumber,
    required this.category,
    required this.priority,
    required this.subject,
    required this.description,
    required this.status,
    this.adminReply,
    this.resolvedAt,
    this.createdAt,
  });

  final String id;
  final String ticketNumber;
  final String category;
  final String priority;
  final String subject;
  final String description;
  final String status;
  final String? adminReply;
  final DateTime? resolvedAt;
  final DateTime? createdAt;

  factory SupportTicketModel.fromJson(Map<String, dynamic> json) {
    return SupportTicketModel(
      id: (json['id'] ?? '').toString(),
      ticketNumber: (json['ticket_number'] ?? '').toString(),
      category: (json['category'] ?? 'general').toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      subject: (json['subject'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      adminReply: json['admin_reply']?.toString(),
      resolvedAt: DateTime.tryParse(json['resolved_at']?.toString() ?? ''),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

class SupportRepository {
  SupportRepository(this._client);

  final SupabaseClient? _client;

  Future<List<SupportTicketModel>> listMyTickets() async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      return const [];
    }

    final raw = await client.rpc('customer_list_tickets');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => SupportTicketModel.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<SupportTicketModel?> createTicket({
    required String category,
    required String priority,
    required String subject,
    required String description,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      throw StateError('Please sign in to submit a support ticket.');
    }

    final raw = await client.rpc(
      'customer_create_ticket',
      params: {
        'p_category': category,
        'p_priority': priority,
        'p_subject': subject,
        'p_description': description,
      },
    );

    if (raw is Map) {
      return SupportTicketModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }
}

final supportRepositoryProvider = Provider<SupportRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupportRepository(Supabase.instance.client);
  }
  return SupportRepository(null);
});

