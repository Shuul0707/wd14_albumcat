import 'package:aves/widgets/dialogs/manual_kind.dart';
import 'package:aves/services/palette_search.dart';
import 'package:aves/services/foreground_color.dart';
import 'package:aves/model/entry/extensions/images.dart';
import 'package:aves/model/app_tags.dart';
import 'package:aves/services/color_policy.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:aves/widgets/viewer/entry_viewer_page.dart';
import 'package:flutter/material.dart';

enum MatchMode { balanced, precise, all }

List<HybridHit> visibleHits(HybridResult result, MatchMode mode) {
  if (mode == MatchMode.all) return result.hits;
  final strict = mode == MatchMode.precise;
  if (result.kind == '梗图') {
    return result.hits.where((h) => appTags.manualKind(h.entry.id) == '梗图' || (h.memeScore == null ? !strict : h.memeScore! >= (strict ? .85 : .70))).toList();
  }
  if (result.colorSearch) {
    final shown = <HybridHit>[];
    for (final hit in result.hits) {
      final pass = result.subjectSearch || hit.colorRankIndex == 0 ? (hit.coverage ?? 0) >= (strict ? strictColor : balancedColor) : paletteVisible(hit.coverage ?? 0, hit.colorRankIndex, strict);
      if (!pass) continue;
      final signature = hit.signature;
      if (signature != null && shown.any((h) => h.signature != null && nearCopy(h.signature!, signature))) continue;
      shown.add(hit);
    }
    return shown;
  }
  return result.hits;
}

class SemanticResults extends StatefulWidget {
  final String text;
  final Future<HybridResult> Function() load;
  final bool exactTag;
  const SemanticResults({super.key, required this.text, required this.load, this.exactTag = false});

  @override
  State<SemanticResults> createState() => _SemanticResultsState();
}

class _SemanticResultsState extends State<SemanticResults> {
  late Future<HybridResult> request = widget.load();

  MatchMode mode = MatchMode.balanced;

  void refreshAfterEdit(int generation) {
    if (mounted && generation != appTags.generation) {
      setState(() {
        request = widget.load();
      });
    }
  }

  Widget message(String text) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          TextButton(
            onPressed: () {
              final next = widget.load();
              setState(() {
                request = next;
              });
            },
            child: const Text('重试'),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface),
    child: SafeArea(top: false, child: _buildResults()),
  );

  Widget _buildResults() => FutureBuilder<HybridResult>(
    future: request,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.hasError) return message('搜索失败\n${state.error}');
      final result = state.requireData;
      final origin = result.fromPc ? '电脑已响应' : '手机本地';
      if (result.hits.isEmpty) {
        if (widget.exactTag) return message('当前范围内没有标签「${widget.text}」的图片。请返回全部照片，或检查已有筛选条件。');
        if (result.kind != null) {
          return message('本地已分类 ${result.compared} 张，没有「${result.kind}」。\n请在 AI 打标签时关闭「只标角色」和「跳过已经有标签的图片」。');
        }
        if (result.colorHint != null) return message(result.colorHint!);
        if (result.colorSearch) return message(result.compared == 0 ? '当前范围没有可读取的缩略图，请检查相册范围和照片读取权限。' : '已检查 ${result.compared} 张，未找到匹配的颜色。');
        if (result.compared > 0) return message('$origin · 已比对 ${result.compared} 张，没有明显匹配。');
        return message(result.query.vector == null ? '没有匹配标签，且未收到文字向量。请检查电脑端语义服务。' : '当前范围内有 0 张可比对的图片。请返回全部照片搜索，或检查图片是否已建立索引。');
      }
      final meme = result.kind == '梗图';
      final adjustable = meme || result.colorSearch;
      final hits = visibleHits(result, mode);
      final unknown = result.hits.where((h) => meme ? h.memeScore == null && appTags.manualKind(h.entry.id) == null : h.coverage == null).length;
      final summary = widget.exactTag
          ? '本地标签 · 匹配 ${hits.length} 张'
          : result.kind == null
          ? '$origin · 已比对 ${result.compared} 张 · 候选 ${result.hits.length} 张'
          : '本地分类 · 已分类 ${result.compared} 张 · 匹配 ${result.hits.length} 张';
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('「${widget.text}」 · $summary · 长按修改分类'),
          ),
          if (adjustable) ...[
            Wrap(
              spacing: 6,
              children: [
                for (final option in MatchMode.values)
                  ChoiceChip(
                    label: Text(switch (option) {
                      MatchMode.balanced =>
                        meme
                            ? '均衡 ≥70%'
                            : result.subjectSearch
                            ? '均衡 ≥6分'
                            : '前两色 ≥6%',
                      MatchMode.precise =>
                        meme
                            ? '严格 ≥85%'
                            : result.subjectSearch
                            ? '严格 ≥12分'
                            : '主色 ≥12%',
                      MatchMode.all => '全部候选',
                    }),
                    selected: mode == option,
                    onSelected: (_) => setState(() {
                      mode = option;
                    }),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Text(
                '${meme
                    ? "梗图分类分数"
                    : result.subjectSearch
                    ? "主体色匹配分"
                    : "全图颜色占比"} · 显示 ${hits.length}/${result.hits.length} 张'
                '${unknown == 0
                    ? ""
                    : result.subjectSearch
                    ? " · $unknown 张未评分，仅全部候选可见"
                    : " · $unknown 张未评分，均衡档保留"}'
                '${meme && unknown > 0 ? "，重新打标签可补分" : ""}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
          if (result.colorSearch && mode != MatchMode.all) Text('相似图片只显示一张，全部候选可查看所有版本', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
          if (hits.isEmpty)
            const Expanded(child: Center(child: Text('当前门槛下没有匹配，请切换到全部候选。')))
          else
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160,
                  crossAxisSpacing: 3,
                  mainAxisSpacing: 3,
                ),
                itemCount: hits.length,
                itemBuilder: (context, index) {
                  final hit = hits[index];
                  final entry = hit.entry;
                  final value = meme ? hit.memeScore : hit.coverage;
                  final manual = appTags.manualKind(entry.id);
                  final editable = entry.id > 0 && entry.mimeType.startsWith('image/');
                  return InkWell(
                    onLongPress: !editable
                        ? null
                        : () async {
                            final generation = appTags.generation;
                            await changePictureKind(context, entry.id);
                            refreshAfterEdit(generation);
                          },
                    onTap: () async {
                      final generation = appTags.generation;
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EntryViewerPage(initialEntry: entry),
                        ),
                      );
                      refreshAfterEdit(generation);
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image(
                          image: entry.getThumbnail(extent: 384),
                          fit: BoxFit.cover,
                          semanticLabel: '第 ${index + 1} 张',
                          errorBuilder: (_, _, _) => const Center(child: Text('点开查看原图')),
                        ),
                        if (manual != null)
                          Positioned(
                            top: 4,
                            left: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(5)),
                              child: Text('手动 · $manual', style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          ),
                        if (adjustable && !(meme && manual != null))
                          Positioned(
                            left: 4,
                            bottom: 4,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(5)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                child: Text(value == null ? '未评分' : '${(100 * value).toStringAsFixed(1)}${result.subjectSearch ? ' 分' : '%'}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}
