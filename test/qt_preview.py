#!/usr/bin/env python3
import sys

try:
    from PyQt6.QtWidgets import (
        QApplication, QWidget, QVBoxLayout, QHBoxLayout, QPushButton,
        QCheckBox, QRadioButton, QLineEdit, QComboBox, QProgressBar,
        QSlider, QTabWidget, QLabel, QGroupBox, QTextEdit, QMenu,
        QScrollBar, QSpinBox, QListWidget, QListWidgetItem, QListView
    )
    from PyQt6.QtCore import Qt
    USING_PYQT6 = True
except ImportError:
    try:
        from PyQt5.QtWidgets import (
            QApplication, QWidget, QVBoxLayout, QHBoxLayout, QPushButton,
            QCheckBox, QRadioButton, QLineEdit, QComboBox, QProgressBar,
            QSlider, QTabWidget, QLabel, QGroupBox, QTextEdit, QMenu,
            QScrollBar, QSpinBox, QListWidget, QListWidgetItem, QListView
        )
        from PyQt5.QtCore import Qt
        USING_PYQT6 = False
    except ImportError:
        print("Error: PyQt5 or PyQt6 is required to run this script.")
        print("Install them via pacman/yay: 'sudo pacman -S python-pyqt5' or 'python-pyqt6'")
        sys.exit(1)

class WidgetGallery(QWidget):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(f"Qt Preview ({'PyQt6' if USING_PYQT6 else 'PyQt5'})")
        self.resize(550, 480)
        self.init_ui()

    def init_ui(self):
        main_layout = QVBoxLayout(self)

        # Simulated Titlebar / Header row to showcase minimize, maximize, close icon shapes
        titlebar_layout = QHBoxLayout()
        title_label = QLabel("<b>Qt Theme Preview</b>")
        titlebar_layout.addWidget(title_label)
        titlebar_layout.addStretch()

        # Simulated Min, Max, Close buttons
        btn_min = QPushButton("🗕")
        btn_max = QPushButton("🗖")
        btn_close = QPushButton("🗙")
        
        # Set small size to look like actual decoration buttons
        for btn in [btn_min, btn_max, btn_close]:
            btn.setFixedSize(22, 22)
            titlebar_layout.addWidget(btn)
            
        main_layout.addLayout(titlebar_layout)

        # Tab Widget
        tabs = QTabWidget()
        main_layout.addWidget(tabs)

        # Tab 1: Common Widgets
        tab1 = QWidget()
        tab1_layout = QVBoxLayout(tab1)
        
        # Buttons
        btn_layout = QHBoxLayout()
        btn_normal = QPushButton("Normal Button")
        btn_default = QPushButton("Default Button")
        btn_default.setDefault(True)
        btn_disabled = QPushButton("Disabled Button")
        btn_disabled.setEnabled(False)
        btn_layout.addWidget(btn_normal)
        btn_layout.addWidget(btn_default)
        btn_layout.addWidget(btn_disabled)
        tab1_layout.addLayout(btn_layout)

        # Checkboxes and Radios
        check_layout = QHBoxLayout()
        cb1 = QCheckBox("Checkbox Unchecked")
        cb2 = QCheckBox("Checkbox Checked")
        cb2.setChecked(True)
        rb1 = QRadioButton("Radio 1")
        rb1.setChecked(True)
        rb2 = QRadioButton("Radio 2")
        check_layout.addWidget(cb1)
        check_layout.addWidget(cb2)
        check_layout.addWidget(rb1)
        check_layout.addWidget(rb2)
        tab1_layout.addLayout(check_layout)

        # LineEdit & ComboBox
        input_layout = QHBoxLayout()
        line_edit = QLineEdit()
        line_edit.setPlaceholderText("QLineEdit placeholder text...")
        combo = QComboBox()
        combo.addItems(["Item 1", "Item 2", "Item 3"])
        input_layout.addWidget(line_edit)
        input_layout.addWidget(combo)
        tab1_layout.addLayout(input_layout)

        # Progress bar
        pb = QProgressBar()
        pb.setValue(65)
        tab1_layout.addWidget(pb)

        # Disabled Progress bar
        pb_disabled = QProgressBar()
        pb_disabled.setValue(45)
        pb_disabled.setEnabled(False)
        tab1_layout.addWidget(pb_disabled)

        # Slider
        slider = QSlider(Qt.Orientation.Horizontal)
        slider.setValue(45)
        tab1_layout.addWidget(slider)

        tabs.addTab(tab1, "Widgets")

        # Tab 2: Text Elements
        tab2 = QWidget()
        tab2_layout = QVBoxLayout(tab2)
        text_edit = QTextEdit()
        text_edit.setHtml("<h1>Header 1</h1><p>This is a paragraph inside a <b>QTextEdit</b> using HTML styling.</p>")
        tab2_layout.addWidget(text_edit)
        tabs.addTab(tab2, "Text Area")

        # Tab 3: More Elements
        tab3 = QWidget()
        tab3_layout = QVBoxLayout(tab3)

        # Horizontal layout for vertical widgets
        v_widgets_layout = QHBoxLayout()

        # Vertical Slider
        v_slider_layout = QVBoxLayout()
        v_slider_layout.addWidget(QLabel("V Slider", alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter))
        v_slider = QSlider(Qt.Orientation.Vertical)
        v_slider.setValue(50)
        v_slider_layout.addWidget(v_slider, alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter)
        v_widgets_layout.addLayout(v_slider_layout)

        # Vertical Progress Bar
        v_pb_layout = QVBoxLayout()
        v_pb_layout.addWidget(QLabel("V Progress", alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter))
        v_pb = QProgressBar()
        v_pb.setOrientation(Qt.Orientation.Vertical)
        v_pb.setValue(75)
        v_pb_layout.addWidget(v_pb, alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter)
        v_widgets_layout.addLayout(v_pb_layout)

        # Vertical ScrollBar
        v_sb_layout = QVBoxLayout()
        v_sb_layout.addWidget(QLabel("V ScrollBar", alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter))
        v_sb = QScrollBar(Qt.Orientation.Vertical)
        v_sb.setValue(30)
        v_sb_layout.addWidget(v_sb, alignment=Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter)
        v_widgets_layout.addLayout(v_sb_layout)

        tab3_layout.addLayout(v_widgets_layout)

        # Spin Box row
        spin_layout = QHBoxLayout()
        spin_layout.addWidget(QLabel("SpinBox:"))
        spin_box = QSpinBox()
        spin_box.setValue(5)
        spin_layout.addWidget(spin_box)
        tab3_layout.addLayout(spin_layout)

        # Horizontal ScrollBar
        h_sb_layout = QHBoxLayout()
        h_sb_layout.addWidget(QLabel("H ScrollBar:"))
        h_sb = QScrollBar(Qt.Orientation.Horizontal)
        h_sb.setValue(50)
        h_sb_layout.addWidget(h_sb)
        tab3_layout.addLayout(h_sb_layout)

        tabs.addTab(tab3, "More Elements")

        # Tab 4: File Manager
        tab4 = QWidget()
        tab4_layout = QHBoxLayout(tab4)
        tab4_layout.setContentsMargins(0, 0, 0, 0)
        tab4_layout.setSpacing(0)

        # Sidebar (Lugares favoritos)
        sidebar = QGroupBox()
        sidebar.setTitle("Places")
        sidebar_layout = QVBoxLayout(sidebar)
        sidebar_layout.setContentsMargins(5, 10, 5, 10)
        sidebar_layout.setSpacing(4)
        sidebar.setFixedWidth(130)

        places = ["🏠 Home", "📂 Documents", "📥 Downloads", "🖼️ Pictures", "🎬 Videos", "🗑️ Trash"]
        for p in places:
            btn_place = QPushButton(p)
            btn_place.setStyleSheet("QPushButton { text-align: left; border: none; padding: 5px; }")
            sidebar_layout.addWidget(btn_place)
        sidebar_layout.addStretch()
        tab4_layout.addWidget(sidebar)

        # Main file view container
        file_view = QWidget()
        file_view_layout = QVBoxLayout(file_view)
        
        # Path/Toolbar simulado
        path_layout = QHBoxLayout()
        path_input = QLineEdit("/home/tomas/Documents")
        path_input.setReadOnly(True)
        path_layout.addWidget(path_input)
        file_view_layout.addLayout(path_layout)

        # Real QListWidget to display items and allow native Kvantum selection highlights
        list_widget = QListWidget()
        list_widget.setViewMode(QListView.ViewMode.IconMode if USING_PYQT6 else QListView.IconMode)
        list_widget.setResizeMode(QListView.ResizeMode.Adjust if USING_PYQT6 else QListView.Adjust)
        list_widget.setSelectionMode(QListWidget.SelectionMode.MultiSelection)
        list_widget.setSpacing(15)
        list_widget.setDragEnabled(False)
        list_widget.setStyleSheet("QListWidget { background-color: transparent; border: none; }")

        items = [
            ("📁 Projects", True),
            ("📁 Music", False),
            ("📄 report.pdf", True),
            ("📄 photo.png", False)
        ]

        for name, selected in items:
            item = QListWidgetItem(name)
            item.setTextAlignment(Qt.AlignmentFlag.AlignCenter if USING_PYQT6 else Qt.AlignCenter)
            list_widget.addItem(item)
            if selected:
                item.setSelected(True)

        file_view_layout.addWidget(list_widget)
        
        # Rubberband (Caja de Selección) simulado
        selection_box = QWidget(list_widget)
        selection_box.setGeometry(70, 10, 160, 60)
        selection_box.setStyleSheet("background-color: rgba(49, 145, 255, 0.2); border: 1.5px solid #3191ff; border-radius: 2px;")
        selection_box.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents if USING_PYQT6 else Qt.WA_TransparentForMouseEvents)
        
        tab4_layout.addWidget(file_view)
        tabs.addTab(tab4, "File Manager")

    def contextMenuEvent(self, event):
        context_menu = QMenu(self)
        action1 = context_menu.addAction("Action 1")
        action2 = context_menu.addAction("Action 2")
        context_menu.addSeparator()
        sub_menu = context_menu.addMenu("Submenu")
        sub_menu.addAction("Sub-action 1")
        sub_menu.addAction("Sub-action 2")
        
        try:
            context_menu.exec(event.globalPos())
        except AttributeError:
            context_menu.exec_(event.globalPos())

if __name__ == "__main__":
    app = QApplication(sys.argv)
    print("Active Style:", app.style().objectName())
    gallery = WidgetGallery()
    gallery.show()
    sys.exit(app.exec())
