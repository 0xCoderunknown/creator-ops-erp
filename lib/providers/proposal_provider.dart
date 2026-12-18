import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/firestore_constants.dart';
import '../domain/app_enums.dart';
import '../models/proposal_model.dart';
import '../services/firestore_service.dart';

class ProposalProvider extends ChangeNotifier {
  final FirestoreService _service;

  List<Proposal> _proposals = [];
  StreamSubscription? _subscription;
  bool _streamActive = false;

  bool _isLoading = true;
  String? _error;

  List<Proposal> get proposals => List.unmodifiable(_proposals);

  bool get isLoading => _isLoading;

  String? get error => _error;

  ProposalProvider({FirestoreService? service, bool autoStart = true})
    : _service = service ?? FirestoreService() {
    if (autoStart) {
      syncAuth(true);
    }
  }

  void syncAuth(bool enabled) {
    if (!enabled || !_service.isAvailable) {
      if (_streamActive || _proposals.isNotEmpty) {
        _subscription?.cancel();
        _subscription = null;
        _streamActive = false;
        _proposals = [];
        _isLoading = false;
        _error = null;
        notifyListeners();
      } else if (_isLoading) {
        _isLoading = false;
        notifyListeners();
      }
      return;
    }
    if (_streamActive) return;
    _initProposalStream();
  }

  void _initProposalStream() {
    _streamActive = true;
    _isLoading = true;
    _subscription = _service
        .streamCollection(
          path: CloudPaths.proposals,
          queryBuilder: (query) =>
              query.orderBy('created_at', descending: true),
          builder: (doc) => Proposal.fromFirestore(doc),
        )
        .listen(
          (snapshot) {
            _proposals = snapshot;
            _isLoading = false;
            _error = null;
            notifyListeners();
          },
          onError: (err) {
            _isLoading = false;
            _handleError("Proposal Sync Failed", err);
          },
        );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  // ─── SEARCH & UTILITY ───

  List<Proposal> getProposalsForLead(String leadId) {
    return _proposals.where((p) => p.leadId == leadId).toList();
  }

  Proposal? findById(String id) {
    return _proposals.where((c) => c.id == id).firstOrNull;
  }

  // ─── TITANIUM CRUD OPERATIONS ───

  Future<Proposal> addProposal(Proposal proposal) async {
    try {
      final finalProposal = proposal.id.isEmpty
          ? proposal.copyWith(id: _service.generateId(CloudPaths.proposals))
          : proposal;
      await _service.setData(
        path: '${CloudPaths.proposals}/${finalProposal.id}',
        data: finalProposal.toMap(),
      );
      return finalProposal;
    } catch (e) {
      _handleError("Add Proposal", e);
      rethrow;
    }
  }

  Future<void> updateProposal(Proposal proposal) async {
    try {
      await _service.updateData(
        path: '${CloudPaths.proposals}/${proposal.id}',
        data: proposal.toMap(),
      );
    } catch (e) {
      _handleError("Update Proposal", e);
      rethrow;
    }
  }

  Future<void> updateProposalStatus(String id, ProposalStatus newStatus) async {
    try {
      await _service.updateData(
        path: '${CloudPaths.proposals}/$id',
        data: {CloudFields.status: newStatus.value},
      );
    } catch (e) {
      _handleError("Status Update", e);
      rethrow;
    }
  }

  Future<void> deleteProposal(String id) async {
    try {
      await _service.deleteData('${CloudPaths.proposals}/$id');
    } catch (e) {
      _handleError("Delete Proposal", e);
      rethrow;
    }
  }

  void _handleError(String context, dynamic e) {
    debugPrint("!! PROPOSAL ERROR [$context]: $e");
    _error = e.toString();
    notifyListeners();
  }
}
