import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentReference;
import 'package:flutter/foundation.dart';

import '../config/firestore_constants.dart';
import '../domain/app_enums.dart';
import '../domain/froyo_rules.dart';
import '../models/campaign_model.dart';
import '../models/client_model.dart';
import '../models/log_event_model.dart';
import '../models/project_model.dart';
import '../services/audit_logger_service.dart';
import '../services/firestore_service.dart';

class ProjectProvider extends ChangeNotifier {
  final FirestoreService _service;

  List<Project> _projects = [];
  List<Project> _archivedProjects = [];
  bool _archivedLoaded = false;
  StreamSubscription? _projectSub;
  bool _streamActive = false;

  bool _isLoading = true;
  String? _error;

  List<Project> get projects => List.unmodifiable(_projects);
  List<Project> get archivedProjects => List.unmodifiable(_archivedProjects);
  bool get archivedLoaded => _archivedLoaded;

  bool get isLoading => _isLoading;

  String? get error => _error;

  ProjectProvider({FirestoreService? service, bool autoStart = true})
    : _service = service ?? FirestoreService() {
    if (autoStart) {
      syncAuth(true);
    }
  }

  /// Starts or stops Firestore listeners based on authentication readiness.
  void syncAuth(bool enabled) {
    if (!enabled || !_service.isAvailable) {
      if (_streamActive ||
          _projects.isNotEmpty ||
          _archivedProjects.isNotEmpty) {
        _projectSub?.cancel();
        _projectSub = null;
        _streamActive = false;
        _projects = [];
        _archivedProjects = [];
        _archivedLoaded = false;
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
    _initProjectStream();
  }

  void _initProjectStream() {
    _streamActive = true;
    _isLoading = true;
    _projectSub = _service
        .streamCollection(
          path: CloudPaths.projects,
          queryBuilder: (q) => q.where(
            CloudFields.status,
            whereIn: [
              ProjectStatus.active.value,
              ProjectStatus.completed.value,
            ],
          ),
          builder: (doc) => Project.fromFirestore(doc),
        )
        .listen((list) {
          _projects = list;
          _isLoading = false;
          _error = null;
          notifyListeners();
        }, onError: (err) => _handleError("Project Stream", err));
  }

  /// Loads dropped/archived projects on-demand when viewing Archive or Client profiles.
  Future<void> loadArchivedProjects({bool force = false}) async {
    if (!_service.isAvailable) {
      _archivedLoaded = true;
      return;
    }
    if (_archivedLoaded && !force) return;
    try {
      final list = await _service.getCollection(
        path: CloudPaths.projects,
        queryBuilder: (q) => q.where(
          CloudFields.status,
          whereIn: [ProjectStatus.dropped.value, ProjectStatus.archived.value],
        ),
        builder: (doc) => Project.fromFirestore(doc),
      );
      _archivedProjects = list;
      _archivedLoaded = true;
      _error = null;
      notifyListeners();
    } catch (e) {
      _handleError("Load Archived Projects", e);
    }
  }

  @override
  void dispose() {
    _projectSub?.cancel();
    super.dispose();
  }

  // ===========================================================================
  // PROJECT CRUD
  // ===========================================================================

  Project? projectById(String id) {
    return _projects.where((c) => c.id == id).firstOrNull ??
        _archivedProjects.where((c) => c.id == id).firstOrNull;
  }

  Future<void> addProject(Project p) async {
    try {
      await _service.setData(
        path: '${CloudPaths.projects}/${p.id}',
        data: p.toMap(),
      );
    } catch (e) {
      _handleError("Add Project", e);
      rethrow;
    }
  }

  Future<void> updateProject(Project u) async {
    try {
      await _service.updateData(
        path: '${CloudPaths.projects}/${u.id}',
        data: u.toMap(),
      );
      if (u.status == ProjectStatus.archived ||
          u.status == ProjectStatus.dropped ||
          _archivedProjects.any((p) => p.id == u.id)) {
        _archivedLoaded = false;
        notifyListeners();
      }
    } catch (e) {
      _handleError("Update Project", e);
      rethrow;
    }
  }

  /// Atomically updates project details/payments and writes an audit history event.
  Future<void> updateProjectWithAudit(
    Project updated, {
    required String action,
    required String note,
    LogType type = LogType.project,
    String actor = 'System',
    double? amount,
    String? reason,
  }) async {
    try {
      final batch = _service.batch;
      batch.update(
        _service.getDocumentReference('${CloudPaths.projects}/${updated.id}'),
        updated.toMap(),
      );
      AuditLoggerService.attachLogToBatch(
        service: _service,
        batch: batch,
        projectId: updated.id,
        creatorId: 'AGENCY',
        type: type,
        action: action,
        note: note,
        actor: actor,
        amount: amount,
        reason: reason,
      );
      await batch.commit();

      if (updated.status == ProjectStatus.archived ||
          updated.status == ProjectStatus.dropped ||
          _archivedProjects.any((p) => p.id == updated.id)) {
        _archivedLoaded = false;
        notifyListeners();
      }
    } catch (e) {
      _handleError("Update Project With Audit", e);
      rethrow;
    }
  }

  Future<void> deleteProject(String projectId) async {
    try {
      final projectRef = _service.getDocumentReference(
        '${CloudPaths.projects}/$projectId',
      );
      final refsToDelete = <DocumentReference>[];

      // Sweep nested subcollections since Firestore does not cascade-delete.
      for (final collectionPath in [CloudPaths.campaigns, CloudPaths.history]) {
        final documents = await _service.getCollection(
          path: '${CloudPaths.projects}/$projectId/$collectionPath',
          builder: (doc) => _service.getDocumentReference(
            '${CloudPaths.projects}/$projectId/$collectionPath/${doc.id}',
          ),
        );
        refsToDelete.addAll(documents);
      }
      refsToDelete.add(projectRef);

      // Commit in <= 450-op chunks to stay safely below Firestore's 500-op limit.
      const chunkSize = 450;
      for (var i = 0; i < refsToDelete.length; i += chunkSize) {
        final chunkBatch = _service.batch;
        final end = (i + chunkSize < refsToDelete.length)
            ? i + chunkSize
            : refsToDelete.length;
        for (var j = i; j < end; j++) {
          chunkBatch.delete(refsToDelete[j]);
        }
        await chunkBatch.commit();
      }
      _archivedProjects.removeWhere((p) => p.id == projectId);
      _archivedLoaded = false;
      notifyListeners();
    } catch (e) {
      _handleError("Delete Project Failed", e);
      rethrow;
    }
  }

  // ─── PROJECT CREATION AND ONBOARDING ───
  Future<String> onboardNewProject({
    required Client? newClient,
    required Project project,
    required Campaign initialCampaign,
    String? sourceLeadId,
    String? sourceProposalId,
  }) async {
    final batch = _service.batch;

    // Step 1: Pre-generate unique Firestore IDs so models can refer to each other.
    final finalClientId = (newClient != null && newClient.id.isEmpty)
        ? _service.generateId(CloudPaths.clients)
        : (newClient?.id ?? project.clientId);

    final finalProjectId = project.id.isEmpty
        ? _service.generateId(CloudPaths.projects)
        : project.id;

    final finalCampaignId = initialCampaign.id.isEmpty
        ? _service.generateId(CloudPaths.campaigns)
        : initialCampaign.id;

    // Step 2: Bind cross-references internally.
    final updatedClient = newClient?.copyWith(id: finalClientId);

    final updatedProject = project.id.isEmpty || project.clientId.isEmpty
        ? Project(
            id: finalProjectId,
            clientId: finalClientId,
            projectName: project.projectName,
            leadName: project.leadName,
            dealType: project.dealType,
            status: project.status,
            deadline: project.deadline,
            billingModel: project.billingModel,
            durationMonths: project.durationMonths,
            baseBudget: project.baseBudget,
            gmvBudget: project.gmvBudget,
            isGstExclusive: project.isGstExclusive,
            advanceReceived: project.advanceReceived,
            createdAt: project.createdAt,
          )
        : project;

    final updatedCampaign =
        initialCampaign.id.isEmpty || initialCampaign.projectId.isEmpty
        ? Campaign(
            id: finalCampaignId,
            projectId: finalProjectId,
            title: initialCampaign.title,
            cycleEndDate: initialCampaign.cycleEndDate,
            expenses: initialCampaign.expenses,
            inventoryPool: initialCampaign.inventoryPool,
            assignedCreators: initialCampaign.assignedCreators,
          )
        : initialCampaign;

    // Step 3: Stage new document sets in the batch.
    if (updatedClient != null) {
      batch.set(
        _service.getDocumentReference(
          '${CloudPaths.clients}/${updatedClient.id}',
        ),
        updatedClient.toMap(),
      );
    }

    batch.set(
      _service.getDocumentReference(
        '${CloudPaths.projects}/${updatedProject.id}',
      ),
      updatedProject.toMap(),
    );
    batch.set(
      _service.getDocumentReference(
        '${CloudPaths.projects}/${updatedProject.id}/${CloudPaths.campaigns}/${updatedCampaign.id}',
      ),
      updatedCampaign.toMap(),
    );

    // Step 4: If converting from a lead/proposal, clean up the source records.
    if (sourceLeadId != null) {
      batch.delete(
        _service.getDocumentReference('${CloudPaths.leads}/$sourceLeadId'),
      );
    }
    if (sourceProposalId != null) {
      batch.delete(
        _service.getDocumentReference(
          '${CloudPaths.proposals}/$sourceProposalId',
        ),
      );
    }

    // Step 5: Attach creation audit log to project history.
    AuditLoggerService.attachLogToBatch(
      service: _service,
      batch: batch,
      projectId: updatedProject.id,
      creatorId: 'AGENCY',
      type: LogType.system,
      action: 'PROJECT_CREATED',
      note: 'Project bootstrapped via Wizard.',
    );

    // Step 6: Commit all transactions atomically.
    await batch.commit();
    return finalProjectId;
  }

  Future<List<LogEvent>> fetchProjectExecutionLogs(String projectId) =>
      AuditLoggerService.getProjectLogs(_service, projectId);

  Future<void> completeProject(
    String projectId, {
    required List<Campaign> campaigns,
  }) async {
    await _transitionToClosureStatus(
      projectId,
      targetStatus: ProjectStatus.completed,
      campaigns: campaigns,
      action: 'PROJECT_COMPLETED',
      note: 'Project marked as Completed.',
    );
  }

  Future<void> archiveProject(
    String projectId, {
    required List<Campaign> campaigns,
  }) async {
    await _transitionToClosureStatus(
      projectId,
      targetStatus: ProjectStatus.archived,
      campaigns: campaigns,
      action: 'PROJECT_ARCHIVED',
      note: 'Project officially moved to cold archive.',
    );
  }

  Future<void> _transitionToClosureStatus(
    String projectId, {
    required ProjectStatus targetStatus,
    required List<Campaign> campaigns,
    required String action,
    required String note,
  }) async {
    try {
      final p = projectById(projectId);
      if (p == null) return;

      final audit = FroyoRules.canArchiveProject(p, campaigns);
      if (!audit.isValid) {
        throw Exception(audit.message);
      }

      final updatedProject = p.copyWith(status: targetStatus);
      await updateProjectWithAudit(
        updatedProject,
        action: action,
        note: note,
        type: LogType.system,
      );
    } catch (e) {
      _handleError("Project Status Transition Failed", e);
      rethrow;
    }
  }

  void _handleError(String context, dynamic e) {
    debugPrint("!! PROJECT ERROR [$context]: $e");
    _error = e.toString();
    notifyListeners();
  }
}
