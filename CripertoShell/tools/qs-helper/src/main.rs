mod bluetooth;
mod cursors;
mod custom_launcher;
mod desktop;
mod dir_list;
mod doctor;
mod file_picker;
mod hypr_config;
mod icons;
mod pkg_catalog;
mod share_picker;
mod shortcuts;
mod slurp_call;
mod sys_stats;
mod theme;
mod utils;
mod video_helper;

use std::env;

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        eprintln!("Uso: qs-helper <desktop | dir-list | doctor | file-picker | icons | pkg-catalog | cursors | custom-launcher | share-picker | shortcuts | slurp-call | sys-stats | bluetooth | theme | has-alpha | wallpaper-conf | conf-read | video-prune | wallpaper-vault | --version> [args...]");
        std::process::exit(1);
    }

    let subcmd = args[1].as_str();
    match subcmd {
        "desktop" => desktop::run(&args[2..]),
        "dir-list" => dir_list::run(&args[2..]),
        "doctor" => doctor::run(&args[2..]),
        "file-picker" | "portal-filepicker" => file_picker::run(&args[2..]),
        "hypr-config" => hypr_config::run(&args[2..]),
        "icons" => icons::run(&args[2..]),
        "pkg-catalog" => pkg_catalog::run(&args[2..]),
        "cursors" => cursors::run(&args[2..]),
        "custom-launcher" => custom_launcher::run(&args[2..]),
        "share-picker" => share_picker::run(&args[2..]),
        "shortcuts" => shortcuts::run(&args[2..]),
        "slurp-call" => slurp_call::run(&args[2..]),
        "sys-stats" => sys_stats::run(&args[2..]),
        "bluetooth" => bluetooth::run(&args[2..]),
        "theme" => theme::run_theme(&args[2..]),
        "has-alpha" => theme::run_has_alpha(&args[2..]),
        "wallpaper-conf" => theme::run_wallpaper_conf(&args[2..]),
        "conf-read" => video_helper::run_conf_read(&args[2..]),
        "video-prune" => video_helper::run_video_prune(&args[2..]),
        "wallpaper-vault" => video_helper::run_wallpaper_vault(&args[2..]),
        "-V" | "--version" | "version" => {
            println!("{{\"version\":\"{}\"}}", env!("CARGO_PKG_VERSION"));
        }
        "-h" | "--help" | "help" => {
            println!("qs-helper — Suite de utilidades de alto rendimiento para Quickshell");
            println!("\nSubcomandos disponibles:");
            println!("  desktop         Escanear y parsear archivos .desktop (XDG)");
            println!("  dir-list        Listar archivos de un directorio en JSON (Dock stacks)");
            println!("  doctor          Verificar dependencias, recursos, terminal y gestor de paquetes");
            println!("  file-picker     Abrir selector de archivos vía XDG Desktop Portal");
            println!("  hypr-config     Leer, parchar y compactar overrides Lua de Hyprland");
            println!("  icons           Indexar temas de iconos del sistema");
            println!("  pkg-catalog     Consultar catálogo AppStream/pacman/AUR e iconos");
            println!("  cursors         Extraer vistas previas de cursores X11");
            println!("  custom-launcher Abrir/cerrar CustomLauncher residente (fallback standalone)");
            println!("  share-picker    Selector de pantalla/ventana/workspace/área para XDPH");
            println!("  shortcuts       Administrador de atajos para Hyprland");
            println!("  slurp-call      Solicitar selección al applet residente vía socket UNIX");
            println!("  sys-stats       Leer CPU, RAM, temperatura y red en JSON");
            println!("  bluetooth       Extractor y controlador de estado Bluetooth");
            println!("  theme           Generar paleta Material You y plantillas vía Matugen");
            println!("  has-alpha       Detectar canal alfa/transparencia en PNG/WebP/GIF");
            println!("  wallpaper-conf  Actualizar atómicamente wallpaper.conf");
            println!("  conf-read       Leer claves key=value en formato key\\tvalue");
            println!("  video-prune     Limpiar y acotar caché video_optimized");
            println!("  wallpaper-vault Guardar backup deduplicado de wallpaper en .local (máx 1 GiB)");
            println!("  version         Mostrar versión en formato JSON (-V, --version)");
        }
        unknown => {
            eprintln!("Error: Subcomando desconocido '{}'", unknown);
            std::process::exit(1);
        }
    }
}
