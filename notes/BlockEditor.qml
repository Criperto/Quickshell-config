import QtQuick
import QtQuick.Layouts
import quickshell 1.0
import Quickshell
import "."
import "BlockModel.js" as BlockModel
import "Inline.js" as Inline
import "History.js" as History
import "Anchors.js" as Anchors

Flickable {
    id: root

    property string markdown: ""
    signal markdownEdited(string md)

    property var contextMenu: null
    property int activeBlockBid: -1
    property string documentLead: ""
    property var docHistory: null
    property bool _internalChange: false

    contentWidth: width
    contentHeight: blocksColumn.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ListModel {
        id: blocksModel
    }

    onMarkdownChanged: {
        if (!root._internalChange) {
            root.loadMarkdown(root.markdown);
        }
    }

    function loadMarkdown(md) {
        var res = BlockModel.splitBlocks(md);
        root.documentLead = res.lead;
        blocksModel.clear();
        for (var i = 0; i < res.blocks.length; i++) {
            blocksModel.append(res.blocks[i]);
        }
        root.docHistory = History.createHistory(md);
        root.activeBlockBid = -1;
    }

    function getMarkdown() {
        var blist = [];
        for (var i = 0; i < blocksModel.count; i++) {
            blist.push(blocksModel.get(i));
        }
        return BlockModel.joinBlocks(blist, root.documentLead);
    }

    function requestEditBlock(bid) {
        if (root.activeBlockBid !== bid) {
            root.confirmActiveBlock();
            root.activeBlockBid = bid;
            _focusDelegateForBid(bid);
        }
    }

    function confirmActiveBlock() {
        if (root.activeBlockBid === -1) return;
        var idx = _findBlockIndex(root.activeBlockBid);
        if (idx === -1) {
            root.activeBlockBid = -1;
            return;
        }

        var item = blocksModel.get(idx);
        var reparsed = BlockModel.reparseBlock(item.raw, item.bid);

        if (reparsed.length === 0) {
            blocksModel.remove(idx);
        } else if (reparsed.length === 1) {
            blocksModel.setProperty(idx, "type", reparsed[0].type);
            blocksModel.setProperty(idx, "raw", reparsed[0].raw);
        } else {
            blocksModel.remove(idx);
            for (var k = 0; k < reparsed.length; k++) {
                blocksModel.insert(idx + k, reparsed[k]);
            }
        }

        root.activeBlockBid = -1;
        _saveSnapshot();
    }

    function onBlockRawChanged(bid, newRaw) {
        var idx = _findBlockIndex(bid);
        if (idx !== -1) {
            blocksModel.setProperty(idx, "raw", newRaw);

            // Autoformato al vuelo si escribe espacio al inicio
            var auto = BlockModel.detectAutoformat(newRaw);
            if (auto.matched) {
                var currentType = blocksModel.get(idx).type;
                if (currentType === "paragraph") {
                    blocksModel.setProperty(idx, "type", auto.type);
                }
            }

            // Emitir cambio de markdown sin re-dividir
            root._internalChange = true;
            root.markdownEdited(root.getMarkdown());
            root._internalChange = false;
        }
    }

    function handleBlockEnter(bid, cursorPos) {
        var idx = _findBlockIndex(bid);
        if (idx === -1) return;

        var item = blocksModel.get(idx);
        var raw = item.raw || "";

        // Si el bloque está vacío (ej. viñeta vacía)
        if (raw.trim() === "") {
            blocksModel.setProperty(idx, "type", "paragraph");
            blocksModel.setProperty(idx, "raw", "");
            _saveSnapshot();
            return;
        }

        var firstPart = raw.substring(0, cursorPos);
        var secondPart = raw.substring(cursorPos);

        // Actualizar el primer bloque
        blocksModel.setProperty(idx, "raw", firstPart);
        var repFirst = BlockModel.reparseBlock(firstPart, item.bid);
        if (repFirst.length > 0) {
            blocksModel.setProperty(idx, "type", repFirst[0].type);
        }

        // Crear el bloque siguiente con el resto del contenido
        var nextBid = BlockModel.getNextBid();
        var nextType = "paragraph";
        var repSec = BlockModel.reparseBlock(secondPart, nextBid);
        if (repSec.length > 0) {
            nextType = repSec[0].type;
        }

        var origSep = item.sep || "\n\n";
        blocksModel.setProperty(idx, "sep", "\n\n");
        blocksModel.insert(idx + 1, {
            bid: nextBid,
            type: nextType,
            raw: secondPart,
            sep: origSep
        });

        root.activeBlockBid = nextBid;
        _saveSnapshot();
        _focusDelegateForBid(nextBid);
    }

    function handleBlockBackspaceAtStart(bid) {
        var idx = _findBlockIndex(bid);
        if (idx === -1) return;

        var item = blocksModel.get(idx);
        if (item.raw === "") {
            // Eliminar bloque vacío
            blocksModel.remove(idx);
            if (idx > 0) {
                var prev = blocksModel.get(idx - 1);
                root.activeBlockBid = prev.bid;
                _focusDelegateForBid(prev.bid);
            } else if (blocksModel.count > 0) {
                var first = blocksModel.get(0);
                root.activeBlockBid = first.bid;
                _focusDelegateForBid(first.bid);
            } else {
                root.activeBlockBid = -1;
            }
            _saveSnapshot();
        } else if (idx > 0) {
            // Unir con el bloque anterior
            var prevBlock = blocksModel.get(idx - 1);
            var merged = (prevBlock.raw || "") + item.raw;
            blocksModel.setProperty(idx - 1, "raw", merged);
            blocksModel.remove(idx);
            root.activeBlockBid = prevBlock.bid;
            _focusDelegateForBid(prevBlock.bid);
            _saveSnapshot();
        }
    }

    function focusPreviousBlock(bid) {
        var idx = _findBlockIndex(bid);
        if (idx > 0) {
            root.confirmActiveBlock();
            var prev = blocksModel.get(idx - 1);
            root.activeBlockBid = prev.bid;
            _focusDelegateForBid(prev.bid);
        }
    }

    function focusNextBlock(bid) {
        var idx = _findBlockIndex(bid);
        if (idx !== -1 && idx < blocksModel.count - 1) {
            root.confirmActiveBlock();
            var next = blocksModel.get(idx + 1);
            root.activeBlockBid = next.bid;
            _focusDelegateForBid(next.bid);
        }
    }

    function applyAction(actionId) {
        // Si no hay bloque activo, activar el último o crear uno
        if (root.activeBlockBid === -1) {
            if (blocksModel.count === 0) {
                var newB = { bid: BlockModel.getNextBid(), type: "paragraph", raw: "", sep: "\n\n" };
                blocksModel.append(newB);
                root.activeBlockBid = newB.bid;
            } else {
                root.activeBlockBid = blocksModel.get(blocksModel.count - 1).bid;
            }
        }

        var del = _getDelegateItemForBid(root.activeBlockBid);
        var textEdit = del ? del.findChild("editInput") : null;
        var idx = _findBlockIndex(root.activeBlockBid);

        if (actionId === "bold" || actionId === "italic" || actionId === "underline" || actionId === "strike" || actionId === "inline_code") {
            var marker = "**";
            if (actionId === "italic") marker = "*";
            else if (actionId === "underline") marker = "<u>";
            else if (actionId === "strike") marker = "~~";
            else if (actionId === "inline_code") marker = "`";

            if (textEdit) {
                var s = textEdit.selectionStart;
                var e = textEdit.selectionEnd;
                var res = Inline.toggleWrap(textEdit.text, s, e, marker);
                textEdit.text = res.text;
                textEdit.select(res.newSelStart, res.newSelEnd);
                root.onBlockRawChanged(root.activeBlockBid, res.text);
            }
        } else if (actionId === "h1" || actionId === "h2" || actionId === "h3") {
            var prefix = (actionId === "h1" ? "# " : (actionId === "h2" ? "## " : "### "));
            if (textEdit) {
                var clean = textEdit.text.replace(/^[ \t]*#{1,6}[ \t]*/, "");
                textEdit.text = prefix + clean;
                blocksModel.setProperty(idx, "type", "heading");
                root.onBlockRawChanged(root.activeBlockBid, textEdit.text);
            }
        } else if (actionId === "bullet_list" || actionId === "ordered_list" || actionId === "task_list") {
            var listPfx = (actionId === "bullet_list" ? "- " : (actionId === "ordered_list" ? "1. " : "- [ ] "));
            if (textEdit) {
                textEdit.insert(0, listPfx);
                root.onBlockRawChanged(root.activeBlockBid, textEdit.text);
            }
        } else if (actionId === "quote") {
            if (textEdit) {
                textEdit.insert(0, "> ");
                blocksModel.setProperty(idx, "type", "quote");
                root.onBlockRawChanged(root.activeBlockBid, textEdit.text);
            }
        } else if (actionId === "hr") {
            root.confirmActiveBlock();
            var hrBid = BlockModel.getNextBid();
            blocksModel.insert(idx + 1, { bid: hrBid, type: "hr", raw: "---", sep: "\n\n" });
            root.confirmActiveBlock();
        } else if (actionId === "table") {
            root.confirmActiveBlock();
            var tblBid = BlockModel.getNextBid();
            var tblTpl = "| Columna 1 | Columna 2 |\n| :--- | :--- |\n|  |  |\n|  |  |";
            var insertPos = (idx !== -1) ? idx + 1 : blocksModel.count;
            blocksModel.insert(insertPos, { bid: tblBid, type: "table", raw: tblTpl, sep: "\n\n" });
            root.activeBlockBid = tblBid;
            _focusDelegateForBid(tblBid);
            _saveSnapshot();
        } else if (actionId === "link") {
            if (textEdit) {
                var selText = textEdit.selectedText;
                if (selText) {
                    var sPos = textEdit.selectionStart;
                    textEdit.remove(sPos, textEdit.selectionEnd);
                    textEdit.insert(sPos, "[" + selText + "](url)");
                } else {
                    textEdit.insert(textEdit.cursorPosition, "[texto](url)");
                }
                root.onBlockRawChanged(root.activeBlockBid, textEdit.text);
            }
        }
    }

    function insertImageBlock(src, alt) {
        root.confirmActiveBlock();
        var imgBid = BlockModel.getNextBid();
        var raw = "![" + (alt || "imagen") + "](" + src + ")";
        var insertIdx = blocksModel.count;
        if (root.activeBlockBid !== -1) {
            var curIdx = _findBlockIndex(root.activeBlockBid);
            if (curIdx !== -1) insertIdx = curIdx + 1;
        }
        blocksModel.insert(insertIdx, {
            bid: imgBid,
            type: "image",
            raw: raw,
            sep: "\n\n"
        });
        _saveSnapshot();
    }

    function undo() {
        if (History.canUndo(root.docHistory)) {
            var prevMd = History.undo(root.docHistory);
            if (prevMd !== null) {
                root.loadMarkdown(prevMd);
                root._internalChange = true;
                root.markdownEdited(prevMd);
                root._internalChange = false;
            }
        }
    }

    function redo() {
        if (History.canRedo(root.docHistory)) {
            var nextMd = History.redo(root.docHistory);
            if (nextMd !== null) {
                root.loadMarkdown(nextMd);
                root._internalChange = true;
                root.markdownEdited(nextMd);
                root._internalChange = false;
            }
        }
    }

    function handleLink(link) {
        if (!link) return;
        if (link.startsWith("#")) {
            var anchorId = link.substring(1);
            scrollToAnchor(anchorId);
        } else if (link.startsWith("http://") || link.startsWith("https://") || link.startsWith("mailto:")) {
            Quickshell.execDetached(["xdg-open", link]);
        } else if (link.endsWith(".md") || link.startsWith("./") || link.startsWith("../")) {
            var cleanSlug = link.replace(/^\.\//, "").replace(/\.md$/, "");
            if (NotesService.getNote(cleanSlug)) {
                NotesService.activeSlug = cleanSlug;
            } else {
                console.warn("[BlockEditor] Nota relativa no encontrada:", link);
            }
        }
    }

    function scrollToAnchor(id) {
        if (!id) return;
        var rawList = [];
        for (var i = 0; i < blocksModel.count; i++) rawList.push(blocksModel.get(i));
        var idx = Anchors.buildAnchorIndex(rawList);
        var target = idx[id.toLowerCase()];
        if (!target) return;

        var del = _getDelegateItemForBid(target.bid);
        if (!del) return;

        var targetY = del.y;
        var maxScroll = Math.max(0, contentHeight - height);
        var clampedY = Math.max(0, Math.min(targetY - 10, maxScroll));

        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            scrollAnim.to = clampedY;
            scrollAnim.duration = Math.min(520, Math.max(220, 180 + Math.abs(contentY - clampedY) * 0.25));
            scrollAnim.restart();
        } else {
            contentY = clampedY;
        }
    }

    NumberAnimation {
        id: scrollAnim
        target: root
        property: "contentY"
        easing.type: Easing.InOutCubic
    }

    function focusEnd() {
        if (blocksModel.count > 0) {
            var last = blocksModel.get(blocksModel.count - 1);
            root.requestEditBlock(last.bid);
        }
    }

    function _findBlockIndex(bid) {
        for (var i = 0; i < blocksModel.count; i++) {
            if (blocksModel.get(i).bid === bid) return i;
        }
        return -1;
    }

    function _saveSnapshot() {
        var cur = root.getMarkdown();
        History.pushState(root.docHistory, cur);
        root._internalChange = true;
        root.markdownEdited(cur);
        root._internalChange = false;
    }

    function _getDelegateItemForBid(bid) {
        var idx = _findBlockIndex(bid);
        if (idx !== -1 && idx < blocksRepeater.count) {
            return blocksRepeater.itemAt(idx);
        }
        return null;
    }

    function _focusDelegateForBid(bid) {
        var item = _getDelegateItemForBid(bid);
        if (item && item.item && typeof item.item.focusInput === "function") {
            item.item.focusInput();
        }
    }

    // ── Renderizado en columna no virtualizada ──────────────────────────────
    Column {
        id: blocksColumn
        width: root.width - 24
        x: 12
        y: 12
        spacing: 6

        Repeater {
            id: blocksRepeater
            model: blocksModel

            delegate: Loader {
                id: blockLoader
                width: blocksColumn.width

                readonly property var blockItemData: model
                readonly property bool blockIsEditing: root.activeBlockBid === model.bid

                sourceComponent: {
                    switch (model.type) {
                        case "heading": return headingComp;
                        case "paragraph": return paragraphComp;
                        case "list": return listComp;
                        case "table": return tableComp;
                        case "image": return imageComp;
                        case "quote": return quoteComp;
                        case "hr": return hrComp;
                        case "code": return codeComp;
                        default: return rawComp;
                    }
                }

                Binding {
                    target: blockLoader.item
                    property: "blockData"
                    value: blockLoader.blockItemData
                }

                Binding {
                    target: blockLoader.item
                    property: "isEditing"
                    value: blockLoader.blockIsEditing
                }

                Binding {
                    target: blockLoader.item
                    property: "editor"
                    value: root
                }
            }
        }
    }

    Component { id: paragraphComp; BlockParagraph {} }
    Component { id: headingComp; BlockHeading {} }
    Component { id: listComp; BlockList {} }
    Component { id: tableComp; BlockTable {} }
    Component { id: imageComp; BlockImage {} }
    Component { id: quoteComp; BlockQuote {} }
    Component { id: hrComp; BlockHr {} }
    Component { id: codeComp; BlockCode {} }
    Component { id: rawComp; BlockRaw {} }

    // Clic en el área vacía del lienzo
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: {
            if (root.activeBlockBid !== -1) {
                root.confirmActiveBlock();
            } else {
                root.focusEnd();
            }
        }
    }
}
