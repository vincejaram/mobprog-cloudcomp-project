import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../services/issue_report_service.dart';

class IssueReportScreen extends StatefulWidget {
  const IssueReportScreen({super.key, required this.userId});

  final String userId;

  @override
  State<IssueReportScreen> createState() => _IssueReportScreenState();
}

class _IssueReportScreenState extends State<IssueReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _service = IssueReportService();

  String _category = 'tasks';
  String _severity = 'Medium';
  String? _pendingSubmissionId;
  bool _isSubmitting = false;
  String? _lastReportId;

  static const Map<String, String> _categories = {
    'login': 'Login / Account',
    'tasks': 'Tasks / Scheduling',
    'streaks': 'Streaks',
    'friends': 'Friends / Buddies',
    'proof': 'Proof Submission / Approval',
    'other': 'Other issue',
  };

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;

    // UUID is provided by the caller, never generated in this screen.
    final userId = widget.userId.trim();
    if (userId.isEmpty || userId.length > 128) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Missing or invalid user UUID.')),
      );
      return;
    }


    _pendingSubmissionId ??= const Uuid().v4();
    setState(() => _isSubmitting = true);
    try {
      final reportId = await _service.submitReport(
        userId: userId,
        category: _category,
        severity: _severity,
        submissionId: _pendingSubmissionId!,
        title: _titleController.text,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      setState(() {
        _lastReportId = reportId;
        _category = 'tasks';
        _severity = 'Medium';
        _pendingSubmissionId = null;
      });
      _titleController.clear();
      _descriptionController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Issue report submitted successfully.')),
      );
    } on IssueReportException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unexpected error. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Report an Issue')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.bug_report_outlined,
                            color: scheme.onPrimaryContainer, size: 32),
                        const SizedBox(height: 10),
                        Text(
                          'Found a problem with Buddy System?',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: scheme.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tell us what went wrong. This form reports bugs in the app, not other users.',
                          style: TextStyle(color: scheme.onPrimaryContainer),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_lastReportId != null) ...[
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.check_circle, color: scheme.primary),
                        title: const Text('Report submitted · Pending'),
                        subtitle: SelectableText('Report ID: $_lastReportId'),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Issue category',
                      prefixIcon: Icon(Icons.category_outlined),
                      border: OutlineInputBorder(),
                    ),
                    items: _categories.entries
                        .map((entry) => DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ))
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                _category = value;
                                _pendingSubmissionId = null;
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _severity,
                    decoration: const InputDecoration(
                      labelText: 'Severity',
                      prefixIcon: Icon(Icons.priority_high),
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Low', child: Text('Low')),
                      DropdownMenuItem(value: 'Medium', child: Text('Medium')),
                      DropdownMenuItem(value: 'High', child: Text('High')),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                _severity = value;
                                _pendingSubmissionId = null;
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _titleController,
                    maxLength: 120,
                    onChanged: (_) => _pendingSubmissionId = null,
                    enabled: !_isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Issue title',
                      hintText: 'e.g., Cannot save task',
                      prefixIcon: Icon(Icons.title),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final length = (value ?? '').trim().length;
                      return length >= 3 && length <= 120
                          ? null
                          : 'Enter a title (3–120 characters).';
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _descriptionController,
                    maxLength: 2000,
                    onChanged: (_) => _pendingSubmissionId = null,
                    maxLines: 5,
                    enabled: !_isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'What happened? What were you trying to do?',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final length = (value ?? '').trim().length;
                      return length >= 10 && length <= 2000
                          ? null
                          : 'Describe the issue (10–2000 characters).';
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _isSubmitting ? null : _submit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_outlined),
                    label: Text(_isSubmitting ? 'Submitting...' : 'Submit issue'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Reports are saved with the UUID supplied by the app. '
                    'This prototype does not verify the identity of the submitter. '
                    'Do not include passwords or sensitive information.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
