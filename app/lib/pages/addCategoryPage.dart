import 'package:budget/lume/play_categories.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/plan_style.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/modified/reorderable_list.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/editAssociatedTitlesPage.dart';
import 'package:budget/pages/editCategoriesPage.dart';
import 'package:budget/pages/settingsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/editRowEntry.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/navigationFramework.dart' show snackbarKey;
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/outlinedButtonStacked.dart';
import 'package:budget/widgets/selectCategoryImage.dart';
import 'package:budget/widgets/selectColor.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart' hide SliverReorderableList;
import 'dart:async';
import 'package:budget/colors.dart';
import 'package:flutter/services.dart' hide TextInput;
import 'package:budget/widgets/extraInfoBoxes.dart';
import 'addButton.dart';

class AddCategoryPage extends StatefulWidget {
  AddCategoryPage({
    Key? key,
    this.category,
    required this.routesToPopAfterDelete,
    this.mainCategoryPkWhenSubCategory,
    this.initiallyIsExpense = true,
  }) : super(key: key);

  //When a category is passed in, we are editing that category
  final TransactionCategory? category;
  final RoutesToPopAfterDelete routesToPopAfterDelete;
  final String?
      mainCategoryPkWhenSubCategory; //When this is null, it is a main category not a sub category
  final bool initiallyIsExpense;
  @override
  _AddCategoryPageState createState() => _AddCategoryPageState();
}

class _AddCategoryPageState extends State<AddCategoryPage> {
  bool isMainCategoryWhenCreating = true;
  String? mainCategoryPkForSubcategoryWhenCreating;
  String? selectedTitle;
  late String? selectedImage =
      widget.category == null ? centaventoCategoryIconName('other') : null;
  String? selectedEmoji;
  late Color? selectedColor = widget.category?.colour == null
      ? null
      : HexColor(widget.category?.colour);
  late bool selectedIncome = widget.initiallyIsExpense == false;
  bool? canAddCategory;
  TransactionCategory? widgetCategory;
  List<String>? selectedMembers;
  TextEditingController _titleController = TextEditingController();
  bool userAttemptedToChangeTitle = false;
  FocusNode _titleFocusNode = FocusNode();
  bool _saving = false;
  bool _showNameError = false;
  late bool isSubCategory = widget.mainCategoryPkWhenSubCategory != null ||
      widget.category?.mainCategoryPk != null;

  void setSelectedColor(Color? color) {
    setState(() {
      selectedColor = color;
    });
    determineBottomButton();
    return;
  }

  void setSelectedImage(String? image) {
    setState(() {
      selectedImage = (image ?? "").replaceFirst("assets/categories/", "");
      selectedEmoji = null;
    });
    determineBottomButton();
    return;
  }

  void setSelectedEmoji(String? emoji) {
    setState(() {
      selectedEmoji = emoji;
      selectedImage = null;
    });
    determineBottomButton();
    return;
  }

  void setSelectedTitle(String title,
      {bool userAttemptedToChangeTitlePassed = false,
      bool modifyControllerValue = false}) {
    setState(() {
      selectedTitle = title;
      userAttemptedToChangeTitle =
          title == "" ? false : userAttemptedToChangeTitlePassed;
    });
    if (modifyControllerValue) _titleController.text = title;
    determineBottomButton();
    return;
  }

  bool _typeChosen = false;
  void setSelectedIncome(bool income) {
    setState(() {
      _typeChosen = true;
      selectedIncome = income;
    });
    determineBottomButton();
    return;
  }

  void setSelectedMembers(List<String>? members) {
    if (selectedMembers != null) {
      determineBottomButton();
    }
    setState(() {
      selectedMembers = members;
    });
    return;
  }

  void determineBottomButton() {
    if ((selectedTitle ?? '').trim().isNotEmpty) {
      if (canAddCategory != true)
        this.setState(() {
          canAddCategory = true;
        });
    } else {
      if (canAddCategory != false)
        this.setState(() {
          canAddCategory = false;
        });
    }
  }

  Future<void> addCategory() async {
    if (_saving) return;
    setState(() => _saving = true);
    late final TransactionCategory created;
    TransactionCategory? parent;
    try {
      created = await createTransactionCategory();
      if (!mounted) return;
      final original = widget.category;
      if (original != null &&
          created.name != original.name.trim() &&
          !canRenameCategory(playAccess.plan, original.categoryPk)) {
        setState(() => _saving = false);
        await _showNamePlans();
        return;
      }
      if (!allowStyleChanges(context,
          color: selectedColor,
          image: selectedImage,
          emoji: selectedEmoji,
          previousColor:
              original?.colour == null ? null : HexColor(original!.colour),
          previousImage: original?.iconName,
          previousEmoji: original?.emojiIconName)) {
        setState(() => _saving = false);
        return;
      }
      if (widget.category == null &&
          !await checkCategoryLimit(context, created.mainCategoryPk != null)) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      if (canSelectIfSubCategoryOrMainCategory() &&
          created.mainCategoryPk != null) {
        parent = await database.getCategoryInstance(created.mainCategoryPk!);
      }
      await database.createOrUpdateCategory(
        created,
        insert: widget.category == null,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_copy(
            context,
            'Não foi possível salvar a categoria. Tente novamente.',
            'Could not save the category. Try again.')),
      ));
      return;
    }
    if (!mounted) return;
    if (parent != null && snackbarKey.currentState != null) {
      openSnackbar(SnackbarMessage(
        title: 'subcategory-created'.tr(),
        icon: Icons.subdirectory_arrow_right,
        description: created.name + ' → ' + parent.name,
      ));
    }
    savingHapticFeedback();
    popRoute(context);
  }

  Future<TransactionCategory> createTransactionCategory() async {
    final original = widget.category;
    final name = (selectedTitle ?? '').trim();
    final income = selectedIncome;
    final color = toHexString(selectedColor);
    final image = selectedImage;
    final emoji = selectedEmoji;
    final parentPk = widget.mainCategoryPkWhenSubCategory ??
        original?.mainCategoryPk ??
        (isMainCategoryWhenCreating
            ? null
            : mainCategoryPkForSubcategoryWhenCreating);
    final order = original?.order ??
        (parentPk == null
            ? await database.getAmountOfCategories()
            : await database.getAmountOfSubCategories(parentPk));

    return TransactionCategory(
      categoryPk: original?.categoryPk ?? '-1',
      name: name,
      dateCreated: original?.dateCreated ?? DateTime.now(),
      dateTimeModified: null,
      income: income,
      order: order,
      colour: color,
      iconName: image,
      emojiIconName: emoji,
      methodAdded: original?.methodAdded,
      mainCategoryPk: parentPk,
    );
  }

  Future<void> _requestClose() async {
    if (_saving) return;
    final original = widget.category;
    if (original == null) {
      final changed = (selectedTitle ?? '').trim().isNotEmpty ||
          selectedImage != centaventoCategoryIconName('other') ||
          selectedEmoji != null ||
          selectedColor != null ||
          selectedIncome != !widget.initiallyIsExpense ||
          !isMainCategoryWhenCreating;
      if (changed) {
        discardChangesPopup(context, forceShow: true);
      } else {
        popRoute(context);
      }
      return;
    }
    final current = await createTransactionCategory();
    if (!mounted) return;
    discardChangesPopup(context,
        previousObject: original, currentObject: current);
  }

  bool canSelectIfSubCategoryOrMainCategory() {
    return widget.category == null &&
        widget.mainCategoryPkWhenSubCategory == null &&
        isSubCategory == false;
  }

  @override
  void initState() {
    super.initState();
    playAccess.addListener(_planChanged);
    widgetCategory = widget.category;
    selectedColor = widget.category != null
        ? (widget.category!.colour == null
            ? null
            : HexColor(widget.category!.colour))
        : null;
    if (widget.category != null) {
      setState(() {
        selectedTitle = widget.category?.name;
        selectedImage = widget.category?.iconName;
        selectedEmoji = widget.category?.emojiIconName;
        selectedIncome = widget.category!.income;
        userAttemptedToChangeTitle = true;
      });
      Future.delayed(Duration.zero, () async {
        _titleController.text = selectedTitle ?? "";
        _titleController.selection = TextSelection.fromPosition(
            TextPosition(offset: _titleController.text.length));
        await database.fixOrderCategories(
            mainCategoryPkIfSubCategoryOrderFixing:
                widget.category!.categoryPk);
      });
    }

//Set to false because we can't save until we made some changes
    setState(() {
      canAddCategory = false;
    });
  }

  bool dragDownToDismissEnabled = true;
  int currentReorder = -1;

  void _planChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    playAccess.removeListener(_planChanged);
    _titleFocusNode.dispose();
    _titleController.dispose();
    super.dispose();
  }

  String _copy(BuildContext context, String pt, String en) =>
      Localizations.localeOf(context).languageCode == 'pt' ? pt : en;

  Future<void> _showNamePlans() => showPlans(context,
      'Renomeie as categorias e subcategorias padrão com o Plus.');

  void _openIconPicker() {
    openBottomSheet(
      context,
      PopupFramework(
        title: _copy(context, 'Ícones', 'Icons'),
        child: SelectCategoryImage(
          selectedImage: selectedImage,
          selectedEmoji: selectedEmoji,
          setSelectedImage: setSelectedImage,
          setSelectedEmoji: setSelectedEmoji,
          setSelectedTitle: (suggestion) {
            if (suggestion != null &&
                !userAttemptedToChangeTitle &&
                widget.category == null) {
              setSelectedTitle(
                suggestion.capitalizeFirstofEach,
                modifyControllerValue: true,
              );
            }
          },
        ),
      ),
      showScrollbar: true,
      fullSnap: MediaQuery.textScalerOf(context).scale(16) >= 24,
    );
  }

  void _openParentPicker() {
    openBottomSheet(
      context,
      PopupFramework(
        title: 'select-main-category'.tr(),
        subtitle: 'select-the-main-category-for-this-subcategory'.tr(),
        child: _CategoryParentList(
          onSelected: (category) {
            if (!mounted) return;
            setState(() {
              mainCategoryPkForSubcategoryWhenCreating = category.categoryPk;
              if (!_typeChosen) selectedIncome = category.income;
            });
            determineBottomButton();
          },
        ),
      ),
      showScrollbar: true,
    );
  }

  void _openColorPicker() {
    if (!playAccess.plan.fullStyle) {
      showStylePlans(context);
      return;
    }
    openBottomSheet(
      context,
      PopupFramework(
        title: _copy(context, 'Cor da categoria', 'Category color'),
        child: SelectColor(
          selectedColor: selectedColor,
          setSelectedColor: setSelectedColor,
          previewBuilder: (color) => IconPreview(
            selectedImage: selectedImage,
            selectedEmoji: selectedEmoji,
            selectedColor: color,
            switcherDuration: Duration.zero,
            smallPreview: true,
          ),
        ),
      ),
      showScrollbar: true,
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    if ((selectedTitle ?? '').trim().isEmpty) {
      setState(() => _showNameError = true);
      _titleFocusNode.requestFocus();
      return;
    }
    if (canSelectIfSubCategoryOrMainCategory() &&
        !isMainCategoryWhenCreating &&
        mainCategoryPkForSubcategoryWhenCreating == null) {
      _openParentPicker();
      return;
    }
    if (canAddCategory == true) await addCategory();
  }

  Widget _editorBody(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lockedName =
        !canRenameCategory(playAccess.plan, widget.category?.categoryPk);
    final reserved = widget.category?.categoryPk == '0';
    final name = (selectedTitle ?? '').trim();
    final parentPk = widget.mainCategoryPkWhenSubCategory ??
        widget.category?.mainCategoryPk ??
        mainCategoryPkForSubcategoryWhenCreating;
    final canChooseHierarchy = canSelectIfSubCategoryOrMainCategory();
    final settingType = !reserved;
    final fullStyle = playAccess.plan.fullStyle;
    final palette = fullStyle
        ? const [
            (Color(0xFF73BBAB), 'Jade', 'Jade'),
            (Color(0xFF89A8DD), 'Safira', 'Sapphire'),
            (Color(0xFFB39BD9), 'Lavanda', 'Lavender'),
            (Color(0xFFD69791), 'Argila', 'Clay'),
          ]
        : freePalette;
    final preview = TransactionCategory(
      categoryPk: widget.category?.categoryPk ?? '-1',
      name: name,
      dateCreated: widget.category?.dateCreated ?? DateTime(2000),
      dateTimeModified: null,
      order: 0,
      iconName: selectedImage,
      emojiIconName: selectedEmoji,
      colour: toHexString(selectedColor),
      income: selectedIncome,
    );
    final identity = _CategoryEditorSection(
      title: _copy(context, 'Identificação', 'Identity'),
      icon: Icons.edit_outlined,
      children: [
        TextField(
          key: const ValueKey('category-name-field'),
          readOnly: lockedName,
          canRequestFocus: !lockedName,
          controller: _titleController,
          focusNode: _titleFocusNode,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (value) => setSelectedTitle(
            value,
            userAttemptedToChangeTitlePassed: true,
          ),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: _copy(context, 'Nome', 'Name'),
            suffixIcon: lockedName
                ? IconButton(
                    tooltip: _copy(context, 'Renomear com Plus',
                        'Rename with Plus'),
                    icon: const Icon(Icons.lock_outline),
                    onPressed: _showNamePlans,
                  )
                : null,
            helperText: lockedName
                ? _copy(context, 'Nome padrão. Renomeie com Plus.',
                    'Default name. Rename with Plus.')
                : null,
            helperMaxLines: 3,
            hintText: _copy(context, 'Ex. Alimentação', 'E.g. Food'),
            errorText: _showNameError && name.isEmpty
                ? _copy(context, 'Informe um nome.', 'Enter a name.')
                : null,
          ),
        ),
        if (settingType) ...[
          const SizedBox(height: 16),
          Text(
            _copy(context, 'Tipo de lançamento', 'Transaction type'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final income in [false, true])
                ChoiceChip(
                  avatar: Icon(
                    income
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    color: getColor(
                        context, income ? 'incomeAmount' : 'expenseAmount'),
                    size: 16,
                  ),
                  label: Text(income ? _copy(context,'Renda','Income') : _copy(context,'Gasto','Expense'), textAlign: TextAlign.center),
                  selected: selectedIncome == income,
                  onSelected: (_) => setSelectedIncome(income),
                ),
            ],
          ),
        ] else if (reserved) ...[
          const SizedBox(height: 12),
          Text('balance-correction'.tr(),
              style: TextStyle(color: colors.onSurfaceVariant)),
        ],
      ],
    );

    final style = _CategoryEditorSection(
      title: _copy(context, 'Ícone e cor', 'Icon and color'),
      icon: Icons.palette_outlined,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(centaventoIconRadius(44)),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
            child: Row(
              children: [
                CategoryIcon(
                  category: preview,
                  size: 28,
                  sizePadding: 18,
                  margin: EdgeInsetsDirectional.zero,
                  canEditByLongPress: false,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_copy(context, 'Prévia', 'Preview'),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: colors.onSurfaceVariant)),
                      Text(
                        name.isEmpty
                            ? _copy(context, 'Sem nome', 'Untitled')
                            : name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.center,
          child: OutlinedButton.icon(
            onPressed: _openIconPicker,
            icon: const CentaventoGlyph(
              name: 'appearance',
              fallback: Icons.edit_outlined,
              size: 18,
            ),
            label: Text(_copy(context, 'Escolher ícone', 'Choose icon'), textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _copy(context, 'Cor da categoria', 'Category color'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            _CategoryColorSample(
              label: _copy(context, 'Automática', 'Automatic'),
              color: colors.surfaceContainerHighest,
              automatic: true,
              selected: selectedColor == null,
              onTap: () => setSelectedColor(null),
            ),
            for (final (color, pt, en) in palette)
              _CategoryColorSample(
                label: _copy(context, pt, en),
                color: color,
                selected: selectedColor?.value == color.value,
                onTap: () => setSelectedColor(color),
              ),
            IconButton.outlined(
              tooltip: fullStyle
                  ? _copy(context, 'Mais cores', 'More colors')
                  : 'Mais cores com Plus',
              onPressed: _openColorPicker,
              icon: Icon(fullStyle
                  ? Icons.more_horiz_rounded
                  : Icons.lock_outline_rounded),
            ),
          ],
        ),
      ],
    );

    final hierarchy = !reserved && (canChooseHierarchy || parentPk != null)
        ? _CategoryEditorSection(
            title: _copy(context, 'Hierarquia', 'Hierarchy'),
            icon: Icons.account_tree_outlined,
            children: [
              if (canChooseHierarchy)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('main-category'.tr().capitalizeFirst, textAlign: TextAlign.center),
                      selected: isMainCategoryWhenCreating,
                      onSelected: (_) => setState(() {
                        isMainCategoryWhenCreating = true;
                        mainCategoryPkForSubcategoryWhenCreating = null;
                      }),
                    ),
                    ChoiceChip(
                      label: Text('subcategory'.tr(), textAlign: TextAlign.center),
                      selected: !isMainCategoryWhenCreating,
                      onSelected: (_) => setState(() {
                        isMainCategoryWhenCreating = false;
                      }),
                    ),
                  ],
                ),
              if ((canChooseHierarchy && !isMainCategoryWhenCreating) ||
                  parentPk != null)
                StreamBuilder<TransactionCategory>(
                  key: ValueKey(parentPk),
                  stream: parentPk == null
                      ? null
                      : database.watchCategory(parentPk),
                  builder: (context, snapshot) {
                    final parent = snapshot.data?.name;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.subdirectory_arrow_right),
                      title: Text('main-category'.tr().capitalizeFirst),
                      subtitle: Text(parent ??
                          _copy(context, 'Escolha onde agrupar',
                              'Choose where to group it')),
                      trailing: canChooseHierarchy
                          ? const Icon(Icons.chevron_right_rounded)
                          : null,
                      onTap: canChooseHierarchy ? _openParentPicker : null,
                    );
                  },
                ),
              if (canChooseHierarchy && !isMainCategoryWhenCreating)
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () => openBottomSheet(
                        context, const SampleSubcategoriesPopup()),
                    child: Text(_copy(context, 'Exemplos de agrupamento',
                        'Grouping examples'), textAlign: TextAlign.center),
                  ),
                ),
            ],
          )
        : null;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 12),
          child: LayoutBuilder(builder: (context, bounds) {
            if (bounds.maxWidth >= 690) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        identity,
                        if (hierarchy != null) ...[
                          const SizedBox(height: 12),
                          hierarchy,
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: style),
                ],
              );
            }
            return Column(
              children: [
                identity,
                const SizedBox(height: 12),
                style,
                if (hierarchy != null) ...[
                  const SizedBox(height: 12),
                  hierarchy,
                ],
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _editorFooter(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final editing = widget.category != null;
    return Align(
      alignment: AlignmentDirectional.bottomCenter,
      child: Material(
        color: colors.surface,
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 9, 16, 9),
                child: Align(
                  heightFactor: 1,
                  alignment: Alignment.center,
                  child: FilledButton(
                    key: const ValueKey('save-category'),
                    onPressed: _saving || (editing && canAddCategory != true)
                        ? null
                        : _submit,
                    child: Text(
                      _saving
                          ? _copy(context, 'Salvando…', 'Saving…')
                          : editing
                              ? 'save-changes'.tr()
                              : _copy(context, 'Criar categoria',
                                  'Create category'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget balanceCorrectionCategorySettings = Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 15),
      child: Column(
        children: [
          SizedBox(height: 20),
          TipBox(
            onTap: () {},
            text: "balance-correction-category-info".tr(),
            settingsString: null,
          ),
          SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .secondaryContainer
                  .withOpacity(0.7),
              borderRadius: BorderRadiusDirectional.all(
                  Radius.circular(getPlatform() == PlatformOS.isIOS ? 10 : 15)),
            ),
            child: Column(
              children: [
                SettingsContainerDropdown(
                  icon: appStateSettings["outlinedIcons"]
                      ? Icons.swap_vert_outlined
                      : Icons.swap_vert_rounded,
                  enableBorderRadius: true,
                  title: "amount-color".tr(),
                  initial: appStateSettings["balanceTransferAmountColor"],
                  items: ["green-or-red", "no-color"],
                  getLabel: (item) {
                    return item.tr();
                  },
                  onChanged: (item) {
                    updateSettings("balanceTransferAmountColor", item,
                        updateGlobalState: true);
                  },
                ),
                IgnorePointer(
                  child: TransactionEntry(
                    useHorizontalPaddingConstrained: false,
                    customPadding:
                        EdgeInsetsDirectional.symmetric(horizontal: 8),
                    containerColor: Theme.of(context)
                        .colorScheme
                        .secondaryContainer
                        .withOpacity(0.7),
                    openPage: Container(),
                    transaction: Transaction(
                      transactionPk: "-1",
                      name: "",
                      amount: 100,
                      note: "",
                      categoryFk: "0",
                      walletFk: appStateSettings["selectedWalletPk"],
                      dateCreated: DateTime.now(),
                      income: false,
                      paid: true,
                      skipPaid: false,
                    ),
                  ),
                ),
                SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
    return WillPopScope(
      onWillPop: () async {
        await _requestClose();
        return false;
      },
      child: PageFramework(
        dragDownToDismissEnabled: dragDownToDismissEnabled,
        horizontalPaddingConstrained: true,
        resizeToAvoidBottomInset: true,
        dragDownToDismiss: true,
        expandedHeight: 56,
        capitalizeTitle: false,
        title: widget.category == null
            ? "add-category".tr()
            : "edit-category".tr(),
        onBackButton: _requestClose,
        onDragDownToDismiss: _requestClose,
        actions: [
          widget.category != null &&
                  widget.routesToPopAfterDelete !=
                      RoutesToPopAfterDelete.PreventDelete
              ? IconButton(
                  padding: EdgeInsetsDirectional.all(15),
                  tooltip: "delete-category".tr(),
                  onPressed: () {
                    deleteCategoryPopup(
                      context,
                      category: widgetCategory!,
                      routesToPopAfterDelete: widget.routesToPopAfterDelete,
                    );
                  },
                  icon: Icon(appStateSettings["outlinedIcons"]
                      ? Icons.delete_outlined
                      : Icons.delete_rounded),
                )
              : SizedBox.shrink()
        ],
        staticOverlay: _editorFooter(context),
        slivers: [
          SliverToBoxAdapter(
            child:
                IgnorePointer(ignoring: _saving, child: _editorBody(context)),
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.category?.categoryPk == "0")
                  balanceCorrectionCategorySettings,
                widget.category?.categoryPk == "0" ||
                        widgetCategory == null ||
                        widget.routesToPopAfterDelete ==
                            RoutesToPopAfterDelete.PreventDelete
                    ? SizedBox.shrink()
                    : Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: 20,
                          end: 20,
                          top: 20,
                        ),
                        child: SettingsContainer(
                          isOutlined: true,
                          onTap: () async {
                            if (widget.category != null) {
                              if (isSubCategory) {
                                mergeSubcategoryPopup(context,
                                    subcategoryOriginal: widget.category!,
                                    routesToPopAfterDelete:
                                        widget.routesToPopAfterDelete);
                              } else {
                                mergeCategoryPopup(
                                  context,
                                  categoryOriginal: widget.category!,
                                  routesToPopAfterDelete:
                                      widget.routesToPopAfterDelete,
                                );
                              }
                            }
                          },
                          title: isSubCategory
                              ? "merge-subcategory".tr()
                              : "merge-category".tr(),
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.merge_outlined
                              : Icons.merge_rounded,
                          iconScale: 1,
                          isWideOutlined: true,
                        ),
                      ),
                widgetCategory == null ||
                        widget.routesToPopAfterDelete ==
                            RoutesToPopAfterDelete.PreventDelete ||
                        isSubCategory == false
                    ? SizedBox.shrink()
                    : Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: 20,
                          end: 20,
                          top: 10,
                        ),
                        child: SettingsContainer(
                          isOutlined: true,
                          onTap: () async {
                            makeMainCategoryPopup(context,
                                subcategoryOriginal: widget.category!,
                                routesToPopAfterDelete:
                                    widget.routesToPopAfterDelete);
                          },
                          title: "make-main-category".tr(),
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.inbox_outlined
                              : Icons.inbox_rounded,
                          iconScale: 1,
                          isWideOutlined: true,
                        ),
                      ),
                widget.category?.categoryPk == "0" || widgetCategory == null
                    ? SizedBox.shrink()
                    : SizedBox(height: 20),
                widget.category?.categoryPk == "0" ||
                        widgetCategory == null ||
                        isSubCategory
                    ? SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 20),
                        child: TextFont(
                          text: "subcategories".tr(),
                          textColor: getColor(context, "textLight"),
                          fontSize: 16,
                        ),
                      ),
                widget.category?.categoryPk == "0" || widgetCategory == null
                    ? SizedBox.shrink()
                    : SizedBox(height: 5),
              ],
            ),
          ),
          if ((widget.category?.categoryPk == "0" ||
                  widgetCategory == null ||
                  isSubCategory) ==
              false)
            StreamBuilder<List<TransactionCategory>>(
              stream: database.watchAllSubCategoriesOfMainCategory(
                  widget.category!.categoryPk),
              builder: (context, snapshot) {
                List<TransactionCategory> subCategories = snapshot.data ?? [];
                if (subCategories.length <= 0 &&
                    widget.routesToPopAfterDelete !=
                        RoutesToPopAfterDelete.PreventDelete)
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: 20,
                        end: 20,
                        top: 10,
                        bottom: 8,
                      ),
                      child: SettingsContainer(
                        isOutlined: true,
                        onTap: () async {
                          if (widget.category != null)
                            makeSubCategoryPopup(
                              context,
                              categoryOriginal: widget.category!,
                              routesToPopAfterDelete:
                                  widget.routesToPopAfterDelete,
                            );
                        },
                        title: "make-subcategory".tr(),
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.move_to_inbox_outlined
                            : Icons.move_to_inbox_rounded,
                        iconScale: 1,
                        isWideOutlined: true,
                      ),
                    ),
                  );
                return SliverReorderableList(
                  onReorderStart: (index) {
                    HapticFeedback.heavyImpact();
                    setState(() {
                      dragDownToDismissEnabled = false;
                      currentReorder = index;
                    });
                  },
                  onReorderEnd: (_) {
                    setState(() {
                      dragDownToDismissEnabled = true;
                      currentReorder = -1;
                    });
                  },
                  itemBuilder: (context, index) {
                    TransactionCategory category = subCategories[index];
                    return Padding(
                      key: ValueKey(category.categoryPk),
                      padding:
                          const EdgeInsetsDirectional.symmetric(horizontal: 4),
                      child: EditRowEntry(
                        index: index,
                        canReorder: subCategories.length != 1,
                        currentReorder:
                            currentReorder != -1 && currentReorder != index,
                        padding: EdgeInsetsDirectional.symmetric(
                          vertical: 7,
                          horizontal:
                              getPlatform() == PlatformOS.isIOS ? 17 : 7,
                        ),
                        canDelete: widget.routesToPopAfterDelete !=
                            RoutesToPopAfterDelete.PreventDelete,
                        content: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(width: 3),
                            CategoryIcon(
                              categoryPk: category.categoryPk,
                              size: 25,
                              margin: EdgeInsetsDirectional.zero,
                              sizePadding: 20,
                              borderRadius: 1000,
                              category: category,
                              onLongPress: null,
                              onTap: null,
                              canEditByLongPress: false,
                            ),
                            SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextFont(
                                    text: category.name
                                    // +
                                    //     " - " +
                                    //     category.order.toString()
                                    ,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                  StreamBuilder<List<int?>>(
                                    stream: database
                                        .watchTotalCountOfTransactionsInSubCategory(
                                            category.categoryPk),
                                    builder: (context, snapshot) {
                                      if (snapshot.hasData &&
                                          snapshot.data != null) {
                                        return TextFont(
                                          textAlign: TextAlign.start,
                                          text: snapshot.data![0].toString() +
                                              " " +
                                              (snapshot.data![0] == 1
                                                  ? "transaction"
                                                      .tr()
                                                      .toLowerCase()
                                                  : "transactions"
                                                      .tr()
                                                      .toLowerCase()),
                                          fontSize: 14,
                                          textColor: getColor(context, "black")
                                              .withOpacity(0.65),
                                        );
                                      } else {
                                        return TextFont(
                                          textAlign: TextAlign.start,
                                          text: "/ transactions",
                                          fontSize: 14,
                                          textColor: getColor(context, "black")
                                              .withOpacity(0.65),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        onDelete: () async {
                          return (await deleteCategoryPopup(
                                context,
                                category: category,
                                routesToPopAfterDelete:
                                    RoutesToPopAfterDelete.None,
                              )) ==
                              DeletePopupAction.Delete;
                        },
                        openPage: AddCategoryPage(
                          category: category,
                          routesToPopAfterDelete: widget.routesToPopAfterDelete,
                          mainCategoryPkWhenSubCategory:
                              widget.category!.categoryPk,
                        ),
                      ),
                    );
                  },
                  itemCount: subCategories.length,
                  onReorder: (_intPrevious, _intNew) async {
                    TransactionCategory oldCategory =
                        subCategories[_intPrevious];

                    if (_intNew > _intPrevious) {
                      await database.moveCategory(
                        oldCategory.categoryPk,
                        _intNew - 1,
                        oldCategory.order,
                        mainCategoryPk: oldCategory.mainCategoryPk,
                      );
                    } else {
                      await database.moveCategory(
                        oldCategory.categoryPk,
                        _intNew,
                        oldCategory.order,
                        mainCategoryPk: oldCategory.mainCategoryPk,
                      );
                    }
                    return true;
                  },
                );
              },
            ),
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                widget.category?.categoryPk == "0" ||
                        widgetCategory == null ||
                        isSubCategory
                    ? SizedBox.shrink()
                    : Row(
                        children: [
                          Expanded(
                            child: AddButton(
                              openPage: AddCategoryPage(
                                routesToPopAfterDelete:
                                    RoutesToPopAfterDelete.None,
                                mainCategoryPkWhenSubCategory:
                                    widget.category!.categoryPk,
                              ),
                              margin: EdgeInsetsDirectional.only(
                                start: 13,
                                end: 13,
                                bottom: 6,
                                top: 5,
                              ),
                              onTap: () {},
                            ),
                          ),
                        ],
                      ),
                widgetCategory == null || isSubCategory
                    ? SizedBox.shrink()
                    : SizedBox(height: 20),
                if (widget.category != null)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.symmetric(horizontal: 20),
                    child: TextFont(
                      text: "associated-titles".tr(),
                      textColor: getColor(context, "textLight"),
                      fontSize: 16,
                    ),
                  ),
                if (widget.category != null) SizedBox(height: 5),
                if (widget.category != null)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.symmetric(horizontal: 20),
                    child: TextFont(
                      text: "associated-titles-description".tr(),
                      textColor: getColor(context, "textLight"),
                      fontSize: 13,
                      maxLines: 10,
                    ),
                  ),
                if (widget.category != null) SizedBox(height: 10),
                if (widget.category != null)
                  Row(
                    children: [
                      Expanded(
                        child: AddButton(
                            margin: EdgeInsetsDirectional.only(
                              start: 15,
                              end: 15,
                              bottom: 9,
                              top: 4,
                            ),
                            onTap: () {
                              if (canAddCategory != true)
                                setState(() {
                                  canAddCategory = true;
                                });
                              openBottomSheet(
                                context,
                                popupWithKeyboard: true,
                                AddTitle(category: widget.category),
                              );
                            }),
                      ),
                    ],
                  ),
                if (widget.category != null)
                  StreamBuilder<List<TransactionAssociatedTitle>>(
                      stream: database.watchAllAssociatedTitlesInCategory(
                        widget.category == null
                            ? "-1"
                            : widget.category!.categoryPk,
                        limit: 30,
                      ),
                      builder: (context, snapshot) {
                        // print(snapshot.data);
                        if (snapshot.hasData &&
                            (snapshot.data ?? []).length > 0) {
                          return Column(
                            children: [
                              for (int i = 0; i < snapshot.data!.length; i++)
                                Builder(builder: (context) {
                                  TransactionAssociatedTitle associatedTitle =
                                      snapshot.data![i];
                                  return Padding(
                                    padding:
                                        const EdgeInsetsDirectional.symmetric(
                                            horizontal: 15),
                                    child: AssociatedTitleContainer(
                                      title: associatedTitle,
                                      setTitle: (text) async {
                                        await database
                                            .createOrUpdateAssociatedTitle(
                                          TransactionAssociatedTitle(
                                            associatedTitlePk: associatedTitle
                                                .associatedTitlePk,
                                            categoryFk: widget.category == null
                                                ? "-1"
                                                : widget.category!.categoryPk,
                                            isExactMatch:
                                                associatedTitle.isExactMatch,
                                            title: text.trim(),
                                            dateCreated: DateTime.now(),
                                            dateTimeModified: null,
                                            order: associatedTitle.order,
                                          ),
                                        );
                                      },
                                    ),
                                  );
                                }),
                            ],
                          );
                        }
                        return SizedBox();
                      }),
                SizedBox(height: 80),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryParentList extends StatefulWidget {
  const _CategoryParentList({required this.onSelected});

  final ValueChanged<TransactionCategory> onSelected;

  @override
  State<_CategoryParentList> createState() => _CategoryParentListState();
}

class _CategoryParentListState extends State<_CategoryParentList> {
  late Stream<List<TransactionCategory>> _parents =
      database.watchAllCategories();

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: InputDecoration(
            labelText: portuguese ? 'Buscar categoria' : 'Search categories',
            prefixIcon: const Icon(Icons.search_rounded),
          ),
          onChanged: (value) {
            final search = value.trim();
            setState(() => _parents = database.watchAllCategories(
                  searchFor: search.isEmpty ? null : search,
                ));
          },
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<TransactionCategory>>(
          stream: _parents,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(portuguese
                  ? 'Não foi possível carregar as categorias.'
                  : 'Could not load the categories.');
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final parents =
                snapshot.data!.where((item) => item.categoryPk != '0');
            if (parents.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(portuguese
                    ? 'Nenhuma categoria principal encontrada.'
                    : 'No parent categories found.'),
              );
            }
            return Column(
              children: [
                for (final parent in parents)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: CategoryIcon(
                      category: parent,
                      size: 21,
                      sizePadding: 15,
                      margin: EdgeInsetsDirectional.zero,
                      canEditByLongPress: false,
                    ),
                    title: Text(parent.name),
                    subtitle: Text((parent.income ? 'income' : 'expense').tr()),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      widget.onSelected(parent);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CategoryEditorSection extends StatelessWidget {
  const _CategoryEditorSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 19, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _CategoryColorSample extends StatelessWidget {
  const _CategoryColorSample({
    required this.label,
    this.automatic = false,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool automatic;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(centaventoIconRadius(48)),
    );
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: color,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(centaventoIconRadius(30)),
                      side: selected
                          ? BorderSide(color: colors.onSurface, width: 2)
                          : BorderSide.none,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: 30,
                    child: selected
                        ? Center(
                            child: Icon(Icons.check_rounded,
                                size: 16,
                                color: readableForeground(
                                    Colors.black, color, 4.5)),
                          )
                        : automatic
                            ? Icon(Icons.auto_awesome_outlined,
                                size: 16, color: colors.onSurface)
                            : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AddTitle extends StatefulWidget {
  const AddTitle({required this.category, super.key});
  final TransactionCategory? category;
  @override
  State<AddTitle> createState() => _AddTitleState();
}

class _AddTitleState extends State<AddTitle> {
  String selectedText = "";
  @override
  Widget build(BuildContext context) {
    return PopupFramework(
      title: "set-title".tr(),
      child: SelectText(
        enableButton: selectedText.trim().length > 0,
        buttonLabel: "set-title".tr(),
        setSelectedText: (value) {
          setState(() {
            selectedText = value;
          });
        },
        labelText: "set-title".tr(),
        placeholder: "title-placeholder".tr(),
        nextWithInput: (text) async {
          int length = await database.getAmountOfAssociatedTitles();
          await database.createOrUpdateAssociatedTitle(
            insert: true,
            TransactionAssociatedTitle(
              associatedTitlePk: "-1",
              categoryFk:
                  widget.category == null ? "-1" : widget.category!.categoryPk,
              isExactMatch: false,
              title: text.trim(),
              dateCreated: DateTime.now(),
              dateTimeModified: null,
              order: length,
            ),
          );
        },
      ),
    );
  }
}

class AssociatedTitleContainer extends StatelessWidget {
  const AssociatedTitleContainer({
    Key? key,
    required this.title,
    required this.setTitle,
  }) : super(key: key);

  final TransactionAssociatedTitle title;
  final Function(String) setTitle;

  @override
  Widget build(BuildContext context) {
    String titleName = title.title;
    Color backgroundColor = appStateSettings["materialYou"]
        ? dynamicPastel(
            context, Theme.of(context).colorScheme.secondaryContainer,
            amountLight: 0, amountDark: 0.6)
        : getColor(context, "lightDarkAccent");

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8.0),
      child: Tappable(
        onTap: () {
          openBottomSheet(
            context,
            popupWithKeyboard: true,
            PopupFramework(
              title: "set-title".tr(),
              child: SelectText(
                buttonLabel: "set-title".tr(),
                setSelectedText: (text) {
                  titleName = text;
                  setTitle(text);
                },
                labelText: "set-title".tr(),
                selectedText: titleName,
                placeholder: "title-placeholder".tr(),
              ),
            ),
          );
        },
        borderRadius: 15,
        color: backgroundColor,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 25, vertical: 15),
                child: TextFont(
                  text: title.title,
                  fontSize: 16.5,
                ),
              ),
            ),
            Tappable(
              onTap: () async {
                deleteAssociatedTitlePopup(
                  context,
                  title: title,
                  routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                );
              },
              borderRadius: 15,
              color: backgroundColor,
              child: Padding(
                padding: const EdgeInsetsDirectional.all(14),
                child: Icon(
                  appStateSettings["outlinedIcons"]
                      ? Icons.close_outlined
                      : Icons.close_rounded,
                  size: 25,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// class IncomeTypeButton extends StatelessWidget {
//   const IncomeTypeButton(
//       {Key? key, required this.onTap, required this.selectedIncome})
//       : super(key: key);
//   final VoidCallback onTap;
//   final bool selectedIncome;
//   @override
//   Widget build(BuildContext context) {
//     return Tappable(
//       onTap: onTap,
//       borderRadius: 10,
//       child: Padding(
//         padding: const EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 6),
//         child: Row(
//           children: [
//             ButtonIcon(
//               onTap: onTap,
//               icon: selectedIncome
//                   ? appStateSettings["outlinedIcons"] ? Icons.exit_to_app_outlined : Icons.exit_to_app_rounded
//                   : appStateSettings["outlinedIcons"] ? Icons.logout_outlined : Icons.logout_rounded,
//               size: 41,
//             ),
//             SizedBox(width: 15),
//             Expanded(
//               child: TextFont(
//                 text: selectedIncome == false ? "expense".tr() : "income".tr(),
//                 fontWeight: FontWeight.bold,
//                 fontSize: 26,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

class SampleSubcategoriesPopup extends StatelessWidget {
  const SampleSubcategoriesPopup({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupFramework(
      title: "subcategories".tr(),
      subtitle: "subcategories-description".tr(),
      child: Column(
        children: [
          TextFont(
            text: "examples".tr(),
            fontSize: 16,
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 10),
          OutlinedContainer(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10, vertical: 3),
              child: Column(
                children: [
                  FakeCategoryEntryPlaceholder(
                    iconName: "coffee.png",
                    categoryName: "drinks".tr(),
                    showAsSubcategory: false,
                  ),
                  Wrap(
                    direction: Axis.horizontal,
                    runAlignment: WrapAlignment.center,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FakeCategoryEntryPlaceholder(
                        iconName: "coffee-cup.png",
                        categoryName: "coffee".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "bubble-tea.png",
                        categoryName: "bubble-tea".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "orange-juice.png",
                        categoryName: "soda".tr(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 10),
          OutlinedContainer(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10, vertical: 3),
              child: Column(
                children: [
                  FakeCategoryEntryPlaceholder(
                    iconName: "theatre.png",
                    categoryName: "entertainment".tr(),
                    showAsSubcategory: false,
                  ),
                  Wrap(
                    direction: Axis.horizontal,
                    runAlignment: WrapAlignment.center,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FakeCategoryEntryPlaceholder(
                        iconName: "popcorn.png",
                        categoryName: "movies".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "music.png",
                        categoryName: "music".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "bowling.png",
                        categoryName: "activities".tr(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 10),
          OutlinedContainer(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10, vertical: 3),
              child: Column(
                children: [
                  FakeCategoryEntryPlaceholder(
                    iconName: "car.png",
                    categoryName: "car".tr(),
                    showAsSubcategory: false,
                  ),
                  Wrap(
                    direction: Axis.horizontal,
                    runAlignment: WrapAlignment.center,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FakeCategoryEntryPlaceholder(
                        iconName: "gas-station.png",
                        categoryName: "gas".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "gears.png",
                        categoryName: "maintenance".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "bill.png",
                        categoryName: "insurance".tr(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 10),
          OutlinedContainer(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10, vertical: 3),
              child: Column(
                children: [
                  FakeCategoryEntryPlaceholder(
                    iconName: "flower.png",
                    categoryName: "beauty".tr(),
                    showAsSubcategory: false,
                  ),
                  Wrap(
                    direction: Axis.horizontal,
                    runAlignment: WrapAlignment.center,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FakeCategoryEntryPlaceholder(
                        iconName: "barber.png",
                        categoryName: "haircut".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "makeup(1).png",
                        categoryName: "touchups".tr(),
                      ),
                      FakeCategoryEntryPlaceholder(
                        iconName: "tshirt.png",
                        categoryName: "clothing".tr(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FakeCategoryEntryPlaceholder extends StatelessWidget {
  const FakeCategoryEntryPlaceholder({
    required this.iconName,
    required this.categoryName,
    this.showAsSubcategory = true,
    super.key,
  });

  final String iconName;
  final String categoryName;
  final bool showAsSubcategory;

  @override
  Widget build(BuildContext context) {
    Widget categoryIcon = CategoryIcon(
      categoryPk: "-1",
      noBackground: true,
      category: TransactionCategory(
        categoryPk: "-1",
        name: "",
        dateCreated: DateTime.now(),
        dateTimeModified: null,
        order: 0,
        income: false,
        iconName: iconName,
        colour: toHexString(Colors.red),
        emojiIconName: null,
      ),
      size: 40,
      sizePadding: showAsSubcategory ? 0 : 20,
      canEditByLongPress: false,
    );
    if (showAsSubcategory) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          bottom: 10,
          start: 5,
          end: 5,
        ),
        child: Tappable(
          color:
              Theme.of(context).colorScheme.secondaryContainer.withOpacity(0.7),
          borderRadius: 10,
          onTap: () {},
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Column(
              children: [
                categoryIcon,
                TextFont(
                  text: categoryName,
                  fontSize: 16,
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Row(
      children: [
        categoryIcon,
        TextFont(
          text: categoryName,
          fontWeight: FontWeight.bold,
          fontSize: 20,
        ),
      ],
    );
  }
}

class IconPreview extends StatelessWidget {
  const IconPreview({
    required this.selectedImage,
    required this.selectedEmoji,
    required this.selectedColor,
    this.smallPreview = false,
    this.switcherDuration = const Duration(milliseconds: 300),
    super.key,
  });
  final String? selectedImage;
  final String? selectedEmoji;
  final Color? selectedColor;
  final bool smallPreview;
  final Duration switcherDuration;
  @override
  Widget build(BuildContext context) {
    return Container(
      height: smallPreview ? 80 : 126,
      padding: smallPreview
          ? null
          : const EdgeInsetsDirectional.only(start: 13, end: 18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: switcherDuration,
            child: CategoryIcon(
              key: ValueKey((selectedImage ?? "") +
                  (selectedEmoji ?? "") +
                  selectedColor.toString()),
              categoryPk: "-1",
              category: TransactionCategory(
                categoryPk: "-1",
                name: "",
                dateCreated: DateTime.now(),
                dateTimeModified: null,
                order: 0,
                income: false,
                iconName: selectedImage,
                colour: toHexString(selectedColor),
                emojiIconName: selectedEmoji,
              ),
              size: smallPreview ? 35 : 50,
              sizePadding: smallPreview ? 25 : 30,
              canEditByLongPress: false,
            ),
          ),
        ],
      ),
    );
  }
}
