#!/usr/bin/env python3
import sys

try:
    import gi
    gi.require_version('Gtk', '4.0')
    from gi.repository import Gtk, Gdk, Gio
except ImportError:
    print("Error: PyGObject and GTK4 are required to run this script.")
    print("Install them via pacman/yay: 'sudo pacman -S python-gobject gtk4'")
    sys.exit(1)

class GTK4WidgetGallery(Gtk.ApplicationWindow):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.set_title("GTK 4 Preview")
        self.set_default_size(800, 480)

        # Titlebar (HeaderBar) to show theme title/close buttons
        self.headerbar = Gtk.HeaderBar()
        self.set_titlebar(self.headerbar)

        self.init_ui()
        self.create_context_menu()

    def init_ui(self):
        # Main layout
        main_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        main_box.set_margin_start(10)
        main_box.set_margin_end(10)
        main_box.set_margin_top(10)
        main_box.set_margin_bottom(10)
        self.set_child(main_box)

        # Notebook (Tab widget)
        notebook = Gtk.Notebook()
        main_box.append(notebook)

        # Tab 1: Widgets
        tab1_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        tab1_box.set_margin_start(10)
        tab1_box.set_margin_end(10)
        tab1_box.set_margin_top(10)
        tab1_box.set_margin_bottom(10)

        # Buttons row
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        btn_normal = Gtk.Button(label="Normal Button")
        
        btn_suggest = Gtk.Button(label="Suggested Action")
        btn_suggest.add_css_class("suggested-action") # Highlights the button in modern themes
        
        btn_disabled = Gtk.Button(label="Disabled Button")
        btn_disabled.set_sensitive(False)
        
        btn_box.append(btn_normal)
        btn_box.append(btn_suggest)
        btn_box.append(btn_disabled)
        tab1_box.append(btn_box)

        # Checkboxes and Radios row
        check_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        cb1 = Gtk.CheckButton(label="Checkbox Unchecked")
        cb2 = Gtk.CheckButton(label="Checkbox Checked")
        cb2.set_active(True)
        
        # Radios in GTK4 are CheckButtons inside a group
        rb1 = Gtk.CheckButton(label="Radio 1")
        rb2 = Gtk.CheckButton(label="Radio 2")
        rb2.set_group(rb1)
        rb2.set_active(True)
        
        check_box.append(cb1)
        check_box.append(cb2)
        check_box.append(rb1)
        check_box.append(rb2)
        tab1_box.append(check_box)

        # Entry and ComboBox row
        input_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        entry = Gtk.Entry()
        entry.set_placeholder_text("Gtk.Entry placeholder text...")
        
        combo = Gtk.ComboBoxText()
        combo.append_text("Item 1")
        combo.append_text("Item 2")
        combo.append_text("Item 3")
        combo.set_active(0)
        
        input_box.append(entry)
        input_box.append(combo)
        tab1_box.append(input_box)

        # Progress bar
        pb = Gtk.ProgressBar()
        pb.set_fraction(0.65)
        tab1_box.append(pb)

        # Slider / Scale
        slider = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        slider.set_value(45)
        tab1_box.append(slider)

        notebook.append_page(tab1_box, Gtk.Label(label="Widgets"))

        # Tab 2: Text Area
        tab2_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        tab2_box.set_margin_start(10)
        tab2_box.set_margin_end(10)
        tab2_box.set_margin_top(10)
        tab2_box.set_margin_bottom(10)
        
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_hexpand(True)
        scrolled.set_vexpand(True)
        
        text_view = Gtk.TextView()
        text_buffer = text_view.get_buffer()
        text_buffer.set_text("Header 1\n\nThis is a paragraph inside a Gtk.TextView using styling.")
        
        scrolled.set_child(text_view)
        tab2_box.append(scrolled)
        
        notebook.append_page(tab2_box, Gtk.Label(label="Text Area"))

        # Tab 3: More Elements
        tab3_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        tab3_box.set_margin_start(10)
        tab3_box.set_margin_end(10)
        tab3_box.set_margin_top(10)
        tab3_box.set_margin_bottom(10)

        # Horizontal layout for vertical widgets
        v_widgets_layout = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=20)
        v_widgets_layout.set_homogeneous(True)

        # Vertical Slider / Scale
        slider_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        slider_v_label = Gtk.Label(label="Vertical Slider")
        slider_v = Gtk.Scale.new_with_range(Gtk.Orientation.VERTICAL, 0, 100, 1)
        slider_v.set_value(50)
        slider_v.set_inverted(True)
        slider_v.set_vexpand(True)
        slider_v_box.append(slider_v_label)
        slider_v_box.append(slider_v)
        v_widgets_layout.append(slider_v_box)

        # Vertical Progress Bar
        pb_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        pb_v_label = Gtk.Label(label="Vertical Progress")
        pb_v = Gtk.ProgressBar()
        pb_v.set_orientation(Gtk.Orientation.VERTICAL)
        pb_v.set_fraction(0.75)
        pb_v.set_vexpand(True)
        pb_v_box.append(pb_v_label)
        pb_v_box.append(pb_v)
        v_widgets_layout.append(pb_v_box)

        # Vertical Scrollbar
        sb_v_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        sb_v_label = Gtk.Label(label="Vertical Scrollbar")
        adj_v = Gtk.Adjustment(value=30, lower=0, upper=100, step_increment=1, page_increment=10, page_size=20)
        sb_v = Gtk.Scrollbar.new(Gtk.Orientation.VERTICAL, adj_v)
        sb_v.set_vexpand(True)
        sb_v_box.append(sb_v_label)
        sb_v_box.append(sb_v)
        v_widgets_layout.append(sb_v_box)

        tab3_box.append(v_widgets_layout)

        # Row of switches and spinbuttons
        misc_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        
        switch_label = Gtk.Label(label="Switch:")
        switch = Gtk.Switch()
        switch.set_active(True)
        
        spin_label = Gtk.Label(label="Spinbutton:")
        adj_spin = Gtk.Adjustment(value=5, lower=0, upper=10, step_increment=1, page_increment=2, page_size=0)
        spin = Gtk.SpinButton.new(adj_spin, 1.0, 0)
        
        misc_box.append(switch_label)
        misc_box.append(switch)
        misc_box.append(spin_label)
        misc_box.append(spin)
        tab3_box.append(misc_box)

        # Horizontal Scrollbar
        sb_h_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        sb_h_label = Gtk.Label(label="H Scrollbar:")
        adj_h = Gtk.Adjustment(value=50, lower=0, upper=100, step_increment=1, page_increment=10, page_size=20)
        sb_h = Gtk.Scrollbar.new(Gtk.Orientation.HORIZONTAL, adj_h)
        sb_h.set_hexpand(True)
        sb_h_box.append(sb_h_label)
        sb_h_box.append(sb_h)
        tab3_box.append(sb_h_box)

        notebook.append_page(tab3_box, Gtk.Label(label="More Elements"))

        # Tab 4: File Manager
        tab4_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)

        # Sidebar (Lugares)
        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        sidebar.set_size_request(130, -1)
        sidebar.add_css_class("sidebar")
        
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
            row.set_child(lbl)
            places_list.append(row)
            
        # Simular que 'Documents' está seleccionado
        places_list.get_row_at_index(1).add_css_class("selected")
        
        sidebar.append(places_list)
        tab4_box.append(sidebar)

        # Separator
        sep = Gtk.Separator(orientation=Gtk.Orientation.VERTICAL)
        tab4_box.append(sep)

        # Main file view
        file_view = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        file_view.set_margin_start(10)
        file_view.set_margin_end(10)
        file_view.set_margin_top(10)
        file_view.set_margin_bottom(10)
        
        # Path Bar
        path_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        path_entry = Gtk.Entry()
        path_entry.set_text("/home/tomas/Documents")
        path_entry.set_editable(False)
        path_box.append(path_entry)
        file_view.append(path_box)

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
            lbl.add_css_class("dim-label")
            
            item_box.append(icon)
            item_box.append(lbl)
            
            flow_child = Gtk.FlowBoxChild()
            flow_child.set_child(item_box)
            if selected:
                flow_child.add_css_class("selected")
            flowbox.append(flow_child)
            
        grid_container.set_child(flowbox)
        
        # Caja de selección (rubberband) simulada
        rubberband_widget = Gtk.Box()
        rubberband_widget.set_size_request(160, 60)
        rubberband_widget.set_halign(Gtk.Align.START)
        rubberband_widget.set_valign(Gtk.Align.START)
        rubberband_widget.set_margin_start(70)
        rubberband_widget.set_margin_top(10)
        rubberband_widget.add_css_class("rubberband")
        
        grid_container.add_overlay(rubberband_widget)
        
        file_view.append(grid_container)
        tab4_box.append(file_view)

        notebook.append_page(tab4_box, Gtk.Label(label="File Manager"))

    def create_context_menu(self):
        # Register window actions (enables action triggers and makes menu items active)
        action_names = ["action1", "action2", "subaction1", "subaction2"]
        for action_name in action_names:
            action = Gio.SimpleAction.new(action_name, None)
            action.connect("activate", self.on_action_activated)
            self.add_action(action)

        # Build standard Gio Menu
        menu_model = Gio.Menu()
        menu_model.append("Action 1", "win.action1")
        menu_model.append("Action 2", "win.action2")
        
        # Submenu
        submenu = Gio.Menu()
        submenu.append("Sub-action 1", "win.subaction1")
        submenu.append("Sub-action 2", "win.subaction2")
        menu_model.append_submenu("Submenu", submenu)

        # Set up PopoverMenu
        self.popover = Gtk.PopoverMenu.new_from_model(menu_model)
        self.popover.set_parent(self.get_child()) # Set parent container
        self.popover.set_has_arrow(False)

        # Event controller for right-click gestures in GTK4
        gesture = Gtk.GestureClick.new()
        gesture.set_button(3) # Right click
        gesture.connect("pressed", self.on_right_click)
        self.add_controller(gesture)

    def on_right_click(self, gesture, n_press, x, y):
        # Position the popover at click coordinates
        rect = Gdk.Rectangle()
        rect.x = int(x)
        rect.y = int(y)
        rect.width = 1
        rect.height = 1
        self.popover.set_pointing_to(rect)
        self.popover.popup()

    def on_action_activated(self, action, parameter):
        print(f"Action '{action.get_name()}' triggered!")

class GTK4Application(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.antigravity.gtk4preview")

    def do_activate(self):
        win = GTK4WidgetGallery(application=self)
        win.present()

if __name__ == "__main__":
    app = GTK4Application()
    sys.exit(app.run(sys.argv))
