import 'package:aves/model/app_tags.dart';
import 'package:aves/services/search_policy.dart';
import 'package:flutter/material.dart';

Future<bool> changePictureKind(BuildContext context, int id) async {
  final manual = appTags.manualKind(id);
  final ai = appTags.aiKinds(id);
  final modelKind = ai.length == 1 ? ai.single : '未确定';
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('修改分类'),
              subtitle: Text('AI 分类 · $modelKind\n手动选择会保留，重新打标签也不会覆盖。'),
            ),
            for (final kind in pictureKinds)
              ListTile(
                title: Text(kind),
                leading: Icon(manual == kind ? Icons.check_circle : Icons.radio_button_unchecked),
                trailing: manual == kind ? const Text('已手动设置') : null,
                onTap: () => Navigator.pop(sheet, kind),
              ),
            if (manual != null)
              ListTile(
                leading: const Icon(Icons.restore),
                title: const Text('恢复 AI 分类'),
                subtitle: Text(ai.length == 1 ? '恢复为$modelKind' : '取消手动设置，暂时没有唯一的 AI 分类'),
                onTap: () => Navigator.pop(sheet, ''),
              ),
            TextButton(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return false;
  try {
    await appTags.setManualKind(id, choice.isEmpty ? null : choice);
    return true;
  } catch (error) {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('分类保存失败'),
          content: Text('$error'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
        ),
      );
    }
    return false;
  }
}

class PictureKindTile extends StatelessWidget {
  final int id;
  const PictureKindTile({super.key, required this.id});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appTags,
    builder: (context, _) {
      final manual = appTags.manualKind(id);
      final ai = appTags.aiKinds(id);
      return Material(
        type: MaterialType.transparency,
        child: ListTile(
          leading: const Icon(Icons.label_outline),
          title: Text(
            manual != null
                ? '手动分类 · $manual'
                : ai.length == 1
                ? 'AI 分类 · ${ai.single}'
                : '未分类',
          ),
          trailing: const Text('修改分类'),
          onTap: () => changePictureKind(context, id),
        ),
      );
    },
  );
}
