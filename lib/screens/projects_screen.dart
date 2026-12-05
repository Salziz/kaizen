import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../controllers/chat_controller.dart';
import '../models/project_item.dart';
import '../widgets/kaizen_logo.dart';
import '../widgets/groq_api_key_modal.dart';
import 'chat_screen.dart';
import 'onboarding_screen.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key, this.controller});

  final ChatController? controller;

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  List<ProjectItem> _projects = [];
  String _selectedFilter = 'All';
  bool _isLoading = true;
  bool _hasGroqKey = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadProjects());
    unawaited(_checkGroqKeyStatus());
  }

  Future<void> _checkGroqKeyStatus() async {
    final savedKey = await _preferences.getString('groq_api_key');
    const envKey = String.fromEnvironment('GROQ_API_KEY');
    if (mounted) {
      setState(() {
        _hasGroqKey =
            (savedKey != null && savedKey.trim().isNotEmpty) ||
            envKey.isNotEmpty;
      });
    }
  }

  /// Sum of every project's monthly estimate. Projects whose cost is
  /// unknown are left out, and the label says so with a "+".
  String _totalBurnLabel() {
    var total = 0.0;
    var unknown = false;
    for (final p in _projects) {
      final value = double.tryParse(
        p.estimatedMonthlyCost.replaceAll(RegExp(r'[^0-9.]'), ''),
      );
      if (value == null) {
        unknown = true;
      } else {
        total += value;
      }
    }
    final rounded = total.round();
    return '\$$rounded${unknown ? '+' : ''}/mo';
  }

  Future<void> _loadProjects() async {
    final raw = await _preferences.getString('saved_projects');
    if (raw != null && raw.isNotEmpty) {
      try {
        final loaded = ProjectItem.decodeList(raw);
        if (mounted) {
          setState(() {
            _projects = loaded;
            _isLoading = false;
          });
          return;
        }
      } catch (_) {
        // Fall back to sample projects
      }
    }

    final samples = ProjectItem.sampleProjects();
    await _preferences.setString(
      'saved_projects',
      ProjectItem.encodeList(samples),
    );
    if (mounted) {
      setState(() {
        _projects = samples;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveProjects() async {
    await _preferences.setString(
      'saved_projects',
      ProjectItem.encodeList(_projects),
    );
  }

  void _openProject(ProjectItem project) {
    // A "Deleted … / Undo" notice shouldn't follow into the chat and cover
    // the message box.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(builder: (_) => ChatScreen(project: project)),
        )
        .then((_) {
          if (mounted) _loadProjects();
        });
  }

  void _showNewProjectModal() {
    final titleController = TextEditingController();
    String selectedDomain = 'AI & LLM Agent';
    String selectedStage = 'Building MVP';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17191F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'New Project',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(modalContext),
                        icon: const Icon(Icons.close, color: Color(0xFFA1A1AA)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'PROJECT NAME',
                    style: TextStyle(
                      color: Color(0xFF71717A),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('new_project_title_input'),
                    controller: titleController,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'e.g. Apex Studio, Pulse Agent',
                      hintStyle: const TextStyle(color: Color(0xFF52525B)),
                      filled: true,
                      fillColor: const Color(0xFF1E2128),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF2A2D35)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFC6F432)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'DOMAIN',
                    style: TextStyle(
                      color: Color(0xFF71717A),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        [
                          'AI & LLM Agent',
                          'Mobile App',
                          'B2B SaaS',
                          'E-Commerce',
                          'DevTools',
                        ].map((d) {
                          final isSelected = selectedDomain == d;
                          return ChoiceChip(
                            label: Text(d),
                            selected: isSelected,
                            onSelected: (val) {
                              if (val) setModalState(() => selectedDomain = d);
                            },
                            selectedColor: const Color(0xFFC6F432),
                            backgroundColor: const Color(0xFF1E2128),
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? const Color(0xFF0B0C0F)
                                  : const Color(0xFFA1A1AA),
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 12,
                            ),
                            side: BorderSide(
                              color: isSelected
                                  ? const Color(0xFFC6F432)
                                  : const Color(0xFF2A2D35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          );
                        }).toList(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      key: const Key('confirm_create_project_button'),
                      onPressed: () {
                        final title = titleController.text.trim().isEmpty
                            ? 'Untitled Project'
                            : titleController.text.trim();
                        final newProj = ProjectItem(
                          id: 'proj-${const Uuid().v4().substring(0, 8)}',
                          title: title,
                          description:
                              'Architecting stack for $selectedDomain.',
                          domain: selectedDomain,
                          stage: selectedStage,
                          tools: ['Evaluating tools...'],
                          estimatedMonthlyCost: '\$0',
                          updatedAt: DateTime.now(),
                          status: 'Evaluating Stack',
                        );
                        setState(() {
                          _projects.insert(0, newProj);
                        });
                        unawaited(_saveProjects());
                        Navigator.pop(modalContext);
                        _openProject(newProj);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC6F432),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Launch Architecture Chat',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward_rounded, size: 16),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _replayOnboarding() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingScreen(
          controller: widget.controller,
          onCompleted: () => Navigator.pop(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF0B0C0F);

    final filteredProjects = _selectedFilter == 'All'
        ? _projects
        : _projects
              .where(
                (p) => p.domain.toLowerCase().contains(
                  _selectedFilter.toLowerCase(),
                ),
              )
              .toList();

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFC6F432)),
              )
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildTopBar(),
                          const SizedBox(height: 20),
                          _buildHeroHeader(),
                          const SizedBox(height: 18),
                          _buildStatsRow(),
                          const SizedBox(height: 20),
                          _buildNewProjectHeroCard(),
                          const SizedBox(height: 22),
                          _buildFilterTabs(),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ),
                  if (filteredProjects.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(
                            'No projects in this category.',
                            style: TextStyle(
                              color: Color(0xFF71717A),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final project = filteredProjects[index];
                          return _buildProjectCard(project);
                        }, childCount: filteredProjects.length),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
      ),
    );
  }

  void _showApiKeyModal() async {
    await showGroqApiKeyModal(context, onKeyChanged: _checkGroqKeyStatus);
  }

  // ---------------------------------------------------------------------------
  // Top App Bar
  // ---------------------------------------------------------------------------
  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const KaizenLogo(size: 24, fontSize: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // API Key / Live Groq mode trigger
            Tooltip(
              message: _hasGroqKey
                  ? 'Groq Live Mode (Active)'
                  : 'Configure Groq API Key',
              child: InkWell(
                key: const Key('api_key_settings_button'),
                onTap: _showApiKeyModal,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _hasGroqKey
                        ? const Color(0xFFC6F432).withValues(alpha: 0.12)
                        : const Color(0xFF17191F),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _hasGroqKey
                          ? const Color(0xFFC6F432)
                          : const Color(0xFF2A2D35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _hasGroqKey ? Icons.bolt_rounded : Icons.key_outlined,
                        size: 13,
                        color: _hasGroqKey
                            ? const Color(0xFFC6F432)
                            : const Color(0xFFA1A1AA),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _hasGroqKey ? 'Live' : 'API Key',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _hasGroqKey
                              ? const Color(0xFFC6F432)
                              : const Color(0xFFA1A1AA),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Replay onboarding trigger (useful for demo day presentation)
            Tooltip(
              message: 'Replay Onboarding Tour',
              child: InkWell(
                key: const Key('replay_onboarding_button'),
                onTap: _replayOnboarding,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF17191F),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2A2D35)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 13,
                        color: Color(0xFFA1A1AA),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Demo',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFA1A1AA),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Hero Title
  // ---------------------------------------------------------------------------
  Widget _buildHeroHeader() {
    return Text.rich(
      key: const Key('projects_heading'),
      const TextSpan(
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1.2,
          letterSpacing: -0.5,
        ),
        children: [
          TextSpan(text: 'Active '),
          TextSpan(
            text: 'Projects',
            style: TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w400,
              color: Color(0xFFE2E8F0),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stats Row
  // ---------------------------------------------------------------------------
  Widget _buildStatsRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF17191F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2D35)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(
            child: _buildStatItem(
              'WORKSPACES',
              '${_projects.length}',
              const Color(0xFFC6F432),
            ),
          ),
          Container(height: 24, width: 1, color: const Color(0xFF2A2D35)),
          Expanded(
            child: _buildStatItem('EST. BURN', _totalBurnLabel(), Colors.white),
          ),
          Container(height: 24, width: 1, color: const Color(0xFF2A2D35)),
          Expanded(
            child: _buildStatItem(
              'CATALOGUE',
              'Verified',
              const Color(0xFFC6F432),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF71717A),
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Hero "+ New Project" Card
  // ---------------------------------------------------------------------------
  Widget _buildNewProjectHeroCard() {
    return GestureDetector(
      key: const Key('create_new_project_card'),
      onTap: _showNewProjectModal,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF17191F),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFFC6F432).withValues(alpha: 0.6),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFC6F432).withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFC6F432),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Color(0xFF0B0C0F),
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Start New Architecture',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Scope tools, calculate upfront burn & trade-offs',
                    style: TextStyle(color: Color(0xFFA1A1AA), fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Color(0xFFA1A1AA),
              size: 14,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Filter Tabs
  // ---------------------------------------------------------------------------
  Widget _buildFilterTabs() {
    final filters = ['All', 'AI', 'Mobile', 'E-Commerce', 'B2B SaaS'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((f) {
          final isSelected = _selectedFilter == f;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              key: Key('filter_tab_$f'),
              onTap: () => setState(() => _selectedFilter = f),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : const Color(0xFF17191F),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? Colors.white : const Color(0xFF2A2D35),
                  ),
                ),
                child: Text(
                  f,
                  style: TextStyle(
                    color: isSelected ? Colors.black : const Color(0xFFA1A1AA),
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Project Card
  // ---------------------------------------------------------------------------
  Widget _buildProjectCard(ProjectItem project) {
    Color statusColor = const Color(0xFFC6F432);
    if (project.status == 'Architecture Ready')
      statusColor = const Color(0xFFC6F432);
    if (project.status == 'In Production')
      statusColor = const Color(0xFF38BDF8);

    return Dismissible(
      key: Key('project_dismissible_${project.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFFEF4444).withValues(alpha: 0.4),
          ),
        ),
        alignment: Alignment.centerRight,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Delete',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            SizedBox(width: 6),
            Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFEF4444),
              size: 20,
            ),
          ],
        ),
      ),
      onDismissed: (_) {
        final removedIndex = _projects.indexOf(project);
        final removedProject = project;
        setState(() {
          _projects.removeAt(removedIndex);
        });
        unawaited(_saveProjects());

        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E2128),
            content: Text(
              'Deleted "${removedProject.title}"',
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            action: SnackBarAction(
              label: 'Undo',
              textColor: const Color(0xFFC6F432),
              onPressed: () {
                setState(() {
                  _projects.insert(removedIndex, removedProject);
                });
                unawaited(_saveProjects());
              },
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF17191F),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF2A2D35)),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openProject(project),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: domain & status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          project.domain.toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF71717A),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              project.status,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Title
                  Text(
                    project.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Description
                  Text(
                    project.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFA1A1AA),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Tools stack pills
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: project.tools.map((tool) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2128),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF2A2D35)),
                        ),
                        child: Text(
                          tool,
                          style: const TextStyle(
                            color: Color(0xFFD4D4D8),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: Color(0xFF2A2D35), height: 1),
                  const SizedBox(height: 12),
                  // Bottom row: cost & relative time
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Est. burn: ',
                            style: TextStyle(
                              color: Color(0xFF71717A),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            project.estimatedMonthlyCost == 'Unknown'
                                ? 'Unknown'
                                : '${project.estimatedMonthlyCost}/mo',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            _formatTime(project.updatedAt),
                            style: const TextStyle(
                              color: Color(0xFF71717A),
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 11,
                            color: Color(0xFF71717A),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
