#!/usr/bin/env python3
import sys

try:
    import gi
    gi.require_version('Gtk', '3.0')
    from gi.repository import Gtk, Gdk
except ImportError:
    print("Error: PyGObject and GTK3 are required to run this script.")
    print("Install them via pacman/yay: 'sudo pacman -S python-gobject gtk3'")
    sys.exit(1)

class GTKWidgetGallery(Gtk.Window):
    def __init__(self):
        super().__init__(title="GTK 3 Preview")
        self.set_default_size(800, 480)
        self.connect("destroy", Gtk.main_quit)
        
        # Enable right-click event handling on window
        self.connect("button-press-event", self.on_button_press_event)
        
        # Titlebar (HeaderBar) to show the minimize/maximize/close buttons of the theme
        self.headerbar = Gtk.HeaderBar()
        self.headerbar.set_show_close_button(True)
        self.headerbar.set_title("CripertoGTK Preview")
        self.headerbar.set_subtitle("GTK 3 Theme Gallery")
        self.set_titlebar(self.headerbar)
        
        self.init_ui()
        self.create_context_menu()

    def init_ui(self):
        # Main layout
        main_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        main_box.set_border_width(10)
        self.add(main_box)

        # Notebook (Tab widget)
        notebook = Gtk.Notebook()
        main_box.pack_start(notebook, True, True, 0)

        # Tab 1: Widgets
        tab1_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        tab1_box.set_border_width(10)

        # Buttons row
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        btn_normal = Gtk.Button(label="Normal Button")
        
        btn_suggest = Gtk.Button(label="Suggested Action")
        btn_suggest.get_style_context().add_class("suggested-action") # Highlights the button in modern themes
        
        btn_disabled = Gtk.Button(label="Disabled Button")
        btn_disabled.set_sensitive(False)
        
        btn_box.pack_start(btn_normal, True, True, 0)
        btn_box.pack_start(btn_suggest, True, True, 0)
        btn_box.pack_start(btn_disabled, True, True, 0)
        tab1_box.pack_start(btn_box, False, False, 0)

        # Checkboxes and Radios row
        check_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        cb1 = Gtk.CheckButton(label="Checkbox Unchecked")
        cb2 = Gtk.CheckButton(label="Checkbox Checked")
        cb2.set_active(True)
        
        rb1 = Gtk.RadioButton(label="Radio 1")
        rb2 = Gtk.RadioButton.new_from_widget(rb1)
        rb2.set_label("Radio 2")
        rb2.set_active(True)
        
        check_box.pack_start(cb1, True, True, 0)
        check_box.pack_start(cb2, True, True, 0)
        check_box.pack_start(rb1, True, True, 0)
        check_box.pack_start(rb2, True, True, 0)
        tab1_box.pack_start(check_box, False, False, 0)

        # Entry and ComboBox row
        input_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        entry = Gtk.Entry()
        entry.set_placeholder_text("Gtk.Entry placeholder text...")
        
        combo = Gtk.ComboBoxText()
        combo.append_text("Item 1")
        combo.append_text("Item 2")
        combo.append_text("Item 3")
        combo.set_active(0)
        
        input_box.pack_start(entry, True, True, 0)
        input_box.pack_start(combo, True, True, 0)
        tab1_box.pack_start(input_box, False, False, 0)

        # Progress bar
        pb = Gtk.ProgressBar()
        pb.set_fraction(0.65)
        tab1_box.pack_start(pb, False, False, 0)

        # Slider / Scale
        slider = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        slider.set_value(45)
        tab1_box.pack_start(slider, False, False, 0)

        notebook.append_page(tab1_box, Gtk.Label(label="Widgets"))

        # Tab 2: Text Area
        tab2_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        tab2_box.set_border_width(10)
        
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_hexpand(True)
        scrolled.set_vexpand(True)
        
        text_view = Gtk.TextView()
        text_buffer = text_view.get_buffer()
        text_buffer.set_text("Header 1\n\nThis is a paragraph inside a Gtk.TextView using styling.")
        
        scrolled.add(text_view)
        tab2_box.pack_start(scrolled, True, True, 0)
        
        notebook.append_page(tab2_box, Gtk.Label(label="Text Area"))

        # Tab 3: More Elements
        tab3_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        tab3_box.set_border_width(10)

        # Horizontal layout for vertical widgets
        v_widgets_layout = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=20)
        v_widgets_layout.set_homogeneous(True)

        # Vertical Slider / Scale
        slider_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        slider_v_label = Gtk.Label(label="Vertical Slider")
        slider_v = Gtk.Scale.new_with_range(Gtk.Orientation.VERTICAL, 0, 100, 1)
        slider_v.set_value(50)
        slider_v.set_inverted(True)
        slider_v.set_size_request(-1, 150)
        slider_v_box.pack_start(slider_v_label, False, False, 0)
        slider_v_box.pack_start(slider_v, True, True, 0)
        v_widgets_layout.pack_start(slider_v_box, True, True, 0)

        # Vertical Progress Bar
        pb_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        pb_v_label = Gtk.Label(label="Vertical Progress")
        pb_v = Gtk.ProgressBar()
        pb_v.set_orientation(Gtk.Orientation.VERTICAL)
        pb_v.set_fraction(0.75)
        pb_v.set_size_request(-1, 150)
        pb_v_box.pack_start(pb_v_label, False, False, 0)
        pb_v_box.pack_start(pb_v, True, True, 0)
        v_widgets_layout.pack_start(pb_v_box, True, True, 0)

        # Vertical Scrollbar
        sb_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        sb_v_label = Gtk.Label(label="Vertical Scrollbar")
        adj_v = Gtk.Adjustment(value=30, lower=0, upper=100, step_increment=1, page_increment=10, page_size=20)
        sb_v = Gtk.Scrollbar.new(Gtk.Orientation.VERTICAL, adj_v)
        sb_v.set_size_request(-1, 150)
        sb_v_box.pack_start(sb_v_label, False, False, 0)
        sb_v_box.pack_start(sb_v, True, True, 0)
        v_widgets_layout.pack_start(sb_v_box, True, True, 0)

        tab3_box.pack_start(v_widgets_layout, True, True, 0)

        # Row of switches and spinbuttons
        misc_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        
        switch_label = Gtk.Label(label="Switch:")
        switch = Gtk.Switch()
        switch.set_active(True)
        
        spin_label = Gtk.Label(label="Spinbutton:")
        adj_spin = Gtk.Adjustment(value=5, lower=0, upper=10, step_increment=1, page_increment=2, page_size=0)
        spin = Gtk.SpinButton.new(adj_spin, 1.0, 0)
        
        misc_box.pack_start(switch_label, False, False, 0)
        misc_box.pack_start(switch, False, False, 0)
        misc_box.pack_start(spin_label, False, False, 0)
        misc_box.pack_start(spin, False, False, 0)
        tab3_box.pack_start(misc_box, False, False, 0)

        # Horizontal Scrollbar
        sb_h_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        sb_h_label = Gtk.Label(label="H Scrollbar:")
        adj_h = Gtk.Adjustment(value=50, lower=0, upper=100, step_increment=1, page_increment=10, page_size=20)
        sb_h = Gtk.Scrollbar.new(Gtk.Orientation.HORIZONTAL, adj_h)
        sb_h_box.pack_start(sb_h_label, False, False, 0)
        sb_h_box.pack_start(sb_h, True, True, 0)
        tab3_box.pack_start(sb_h_box, False, False, 0)

        notebook.append_page(tab3_box, Gtk.Label(label="More Elements"))

        # Tab 4: File Manager
        tab4_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        tab4_box.set_border_width(0)

        # Sidebar (Lugares)
        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        sidebar.set_size_request(130, -1)
        sidebar.get_style_context().add_class("sidebar")
        
        # Usaremos un listbox para los favoritos
        places_list = Gtk.ListBox()
        places_list.set_selection_mode(Gtk.SelectionMode.NONE)
        
        places = ["🏠 Home", "📂 Documents", "📥 Downloads", "🖼️ Pictures", "🎬 Videos", "🗑️ Trash"]
        for p in places:
            row = Gtk.ListBoxRow()
            lbl = Gtk.Label(label=p)
            lbl.set_xalign(0.0)
            lbl.set_margin_start(10)
            lbl.set_margin_top(6)
            lbl.set_margin_bottom(6)
            row.add(lbl)
            places_list.add(row)
            
        # Simular que 'Documents' está seleccionado
        places_list.get_row_at_index(1).get_style_context().add_class("selected")
        
        sidebar.pack_start(places_list, True, True, 0)
        tab4_box.pack_start(sidebar, False, False, 0)

        # Separator
        sep = Gtk.Separator(orientation=Gtk.Orientation.VERTICAL)
        tab4_box.pack_start(sep, False, False, 0)

        # Main file view
        file_view = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        file_view.set_border_width(10)
        
        # Path Bar
        path_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        path_entry = Gtk.Entry()
        path_entry.set_text("/home/tomas/Documents")
        path_entry.set_editable(False)
        path_box.pack_start(path_entry, True, True, 0)
        file_view.pack_start(path_box, False, False, 0)

        # Grid / FlowBox para los archivos usando Overlay
        grid_container = Gtk.Overlay()
        
        flowbox = Gtk.FlowBox()
        flowbox.set_valign(Gtk.Align.START)
        flowbox.set_max_children_per_line(10)
        flowbox.set_selection_mode(Gtk.SelectionMode.NONE)
        
        items = [
            ("📁 Projects", True),
            ("📁 Music", False),
            ("📄 report.pdf", True),
            ("📄 photo.png", False)
        ]
        
        for name, selected in items:
            item_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            item_box.set_size_request(90, 80)
            item_box.set_margin_start(5)
            item_box.set_margin_top(5)
            
            icon = Gtk.Label()
            icon.set_markup(f"<span size='24000'>{name.split()[0]}</span>")
            lbl = Gtk.Label(label=name.split()[1])
            lbl.get_style_context().add_class("dim-label")
            
            item_box.pack_start(icon, True, True, 0)
            item_box.pack_start(lbl, False, False, 0)
            
            flow_child = Gtk.FlowBoxChild()
            flow_child.add(item_box)
            if selected:
                flow_child.get_style_context().add_class("selected")
            flowbox.add(flow_child)
            
        grid_container.add(flowbox)
        
        # Caja de selección (rubberband) simulada usando la clase CSS de GTK
        rubberband_widget = Gtk.Box()
        rubberband_widget.set_size_request(160, 60)
        rubberband_widget.set_halign(Gtk.Align.START)
        rubberband_widget.set_valign(Gtk.Align.START)
        rubberband_widget.set_margin_start(70)
        rubberband_widget.set_margin_top(10)
        rubberband_widget.get_style_context().add_class("rubberband")
        
        # Colocar el rubberband sobre la grilla en el Overlay
        grid_container.add_overlay(rubberband_widget)
        
        file_view.pack_start(grid_container, True, True, 0)
        tab4_box.pack_start(file_view, True, True, 0)

        notebook.append_page(tab4_box, Gtk.Label(label="File Manager"))

    def create_context_menu(self):
        self.menu = Gtk.Menu()
        
        item1 = Gtk.MenuItem(label="Action 1")
        item2 = Gtk.MenuItem(label="Action 2")
        separator = Gtk.SeparatorMenuItem()
        
        # Submenu
        sub_item = Gtk.MenuItem(label="Submenu")
        sub_menu = Gtk.Menu()
        sub_item.set_submenu(sub_menu)
        
        sub_action1 = Gtk.MenuItem(label="Sub-action 1")
        sub_action2 = Gtk.MenuItem(label="Sub-action 2")
        sub_menu.append(sub_action1)
        sub_menu.append(sub_action2)
        
        self.menu.append(item1)
        self.menu.append(item2)
        self.menu.append(separator)
        self.menu.append(sub_item)
        self.menu.show_all()

    def on_button_press_event(self, widget, event):
        if event.button == 3: # Right click
            self.menu.popup_at_pointer(event)
            return True
        return False

if __name__ == "__main__":
    Gtk.init(sys.argv)
    gallery = GTKWidgetGallery()
    gallery.show_all()
    Gtk.main()
