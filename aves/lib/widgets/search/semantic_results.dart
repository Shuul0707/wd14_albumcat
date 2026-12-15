import 'package:aves/model/entry/extensions/images.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:aves/widgets/viewer/entry_viewer_page.dart';
import 'package:flutter/material.dart';

class SemanticResults extends StatefulWidget {
  final String text;
  final Future<HybridResult> Function() load;
  const SemanticResults({super.key, required this.text, required this.load});

  @override
  State<SemanticResults> createState() => _SemanticResultsState();
}

class _SemanticResultsState extends State<SemanticResults> {
  late Future<HybridResult> request = widget.load();

  Widget message(String text) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center),
        TextButton(onPressed: () {
          final next = widget.load();
          setState(() { request = next; });
        }, child: const Text('重试')),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: _buildResults(),
  );

  Widget _buildResults() => FutureBuilder<HybridResult>(
    future: request,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.hasError) return message('语义搜索失败\n${state.error}');
      final result = state.requireData;
      final origin = result.fromPc ? '电脑已响应' : '手机本地';
      if (result.hits.isEmpty) {
        if (result.kind != null) {
          return message('本地已分类 ${result.compared} 张，没有「${result.kind}」。\n请在 AI 打标签时关闭「只标角色」和「跳过已经有标签的图片」。');
        }
        if (result.compared > 0) return message('$origin · 已比对 ${result.compared} 张，没有明显匹配。');
        return message(result.query.vector == null
            ? '没有匹配标签，且未收到文字向量。请检查电脑端语义服务。'
            : '当前范围内有 0 张可比对的图片。请返回全部照片搜索，或检查图片是否已建立索引。');
      }
      final summary = result.kind == null
          ? '$origin · 已比对 ${result.compared} 张 · 候选 ${result.hits.length} 张'
          : '本地分类 · 已分类 ${result.compared} 张 · 匹配 ${result.hits.length} 张';
      return Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('「${widget.text}」 · $summary'),
        ),
        Expanded(child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 160, crossAxisSpacing: 3, mainAxisSpacing: 3,
          ),
          itemCount: result.hits.length,
          itemBuilder: (context, index) {
            final entry = result.hits[index].entry;
            return InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => EntryViewerPage(initialEntry: entry),
              )),
              child: Image(
                image: entry.getThumbnail(extent: 384),
                fit: BoxFit.cover,
                semanticLabel: '第 ${index + 1} 张',
                errorBuilder: (_, _, _) => const Center(child: Text('点开查看原图')),
              ),
            );
          },
        )),
      ]);
    },
  );
}
