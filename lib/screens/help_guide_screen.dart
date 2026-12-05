/**
 * SCOPO: Schermata della guida utente e documentazione tecnica.
 * COSA FA: Visualizza i contenuti della guida estratti dai file di localizzazione,
 *          gestendo la navigazione per argomenti e sezioni tramite scroll.
 * COLLEGATO A: HelpTopics per i contenuti testuali.
 */
import 'package:flutter/material.dart';
import 'package:shockrecord/utils/help_topics_en.dart';

class HelpGuideScreen extends StatefulWidget {
  final String? initialTopicId;

  const HelpGuideScreen({
    super.key,
    this.initialTopicId,
  });

  @override
  State<HelpGuideScreen> createState() => _HelpGuideScreenState();
}

class _HelpGuideScreenState extends State<HelpGuideScreen> {
  final ScrollController _scrollController = ScrollController();

  late final Map<String, GlobalKey> _topicKeys;
  late final Map<String, GlobalKey> _sectionKeys;
  late final Map<String, HelpTopicText> _topicsById;
  late final Map<String, HelpSection> _sectionsById;
  late final Map<String, bool> _expandedSections;

  @override
  void initState() {
    super.initState();

    _topicKeys = {
      for (final topic in helpTopicTexts) topic.id: GlobalKey(),
    };

    _sectionKeys = {
      for (final section in helpSections) section.id: GlobalKey(),
    };

    _topicsById = {
      for (final topic in helpTopicTexts) topic.id: topic,
    };

    _sectionsById = {
      for (final section in helpSections) section.id: section,
    };

    _expandedSections = {
      for (final section in helpSections) section.id: false,
    };

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialTopicId != null && widget.initialTopicId!.isNotEmpty) {
        _openTopicById(widget.initialTopicId!);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String? _findSectionIdForTopic(String topicId) {
    for (final section in helpSections) {
      if (section.topicIds.contains(topicId)) {
        return section.id;
      }
    }
    return null;
  }

  List<HelpTopicText> _topicsInSection(String sectionId) {
    final section = _sectionsById[sectionId];
    if (section == null) return [];

    return section.topicIds
        .where((id) => _topicsById.containsKey(id))
        .map((id) => _topicsById[id]!)
        .toList();
  }

  Future<void> _openTopicById(String topicId) async {
    final topic = _topicsById[topicId];
    if (topic == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Help topic not found: $topicId'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final sectionId = _findSectionIdForTopic(topicId);
    if (sectionId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Section not found for topic: $topicId'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final sectionContext = _sectionKeys[sectionId]?.currentContext;
    if (sectionContext != null) {
      await Scrollable.ensureVisible(
        sectionContext,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    }

    if ((_expandedSections[sectionId] ?? false) == false) {
      setState(() {
        _expandedSections[sectionId] = true;
      });
      await Future.delayed(const Duration(milliseconds: 300));
    }

    if (!mounted) return;

    await _scrollToTopicWithRetry(topicId, retryCount: 8);
  }

  Future<void> _scrollToTopicWithRetry(
      String topicId, {
        int retryCount = 8,
      }) async {
    for (int i = 0; i < retryCount; i++) {
      await Future.delayed(Duration(milliseconds: 100 + (i * 50)));
      if (!mounted) return;

      final targetContext = _topicKeys[topicId]?.currentContext;
      if (targetContext != null) {
        await Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
          alignment: 0.1,
        );
        return;
      }

      if (_scrollController.hasClients) {
        final currentOffset = _scrollController.offset;
        final maxOffset = _scrollController.position.maxScrollExtent;

        if (currentOffset < maxOffset) {
          final jumpSize = 350.0 + (i * 100);
          final nextOffset = (currentOffset + jumpSize).clamp(0.0, maxOffset);

          await _scrollController.animateTo(
            nextOffset,
            duration: const Duration(milliseconds: 200),
            curve: Curves.linear,
          );
        }
      }
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Unable to find topic in section. Try scrolling manually.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Widget _buildTopicCard(HelpTopicText topic) {
    return Container(
      key: _topicKeys[topic.id],
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            topic.title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.orange,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            topic.shortText,
            style: const TextStyle(color: Colors.white),
          ),
          if (topic.bullets.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...topic.bullets.map(
                  (bullet) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Icon(Icons.circle, size: 7, color: Colors.orange),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        bullet,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (topic.ranges.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...topic.ranges.map(
                  (rangeItem) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${rangeItem.label} (${rangeItem.range}): ${rangeItem.meaning}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ],
          if (topic.seeAlso.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'See also',
              style: TextStyle(
                color: Colors.orangeAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: topic.seeAlso
                  .where((id) => _topicsById.containsKey(id))
                  .map(
                    (id) => ActionChip(
                  backgroundColor: Colors.black54,
                  side: const BorderSide(color: Colors.white12),
                  label: Text(
                    _topicsById[id]!.title,
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () => _openTopicById(id),
                ),
              )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(HelpSection section) {
    final topics = _topicsInSection(section.id);
    if (topics.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      key: _sectionKeys[section.id],
      color: Colors.black,
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        key: PageStorageKey('help_section_${section.id}'),
        initiallyExpanded: _expandedSections[section.id] ?? false,
        onExpansionChanged: (value) {
          setState(() {
            _expandedSections[section.id] = value;
          });
        },
        iconColor: Colors.orange,
        collapsedIconColor: Colors.orange,
        title: Text(
          section.title,
          style: const TextStyle(
            color: Colors.orange,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          '${topics.length} topics',
          style: const TextStyle(color: Colors.white54),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: topics.map(_buildTopicCard).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HELP GUIDE'),
        centerTitle: true,
      ),
      backgroundColor: const Color(0xFF121212),
      body: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        children: helpSections.map(_buildSection).toList(),
      ),
    );
  }
}