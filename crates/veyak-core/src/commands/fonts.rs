#[cfg(not(target_os = "android"))]
use font_kit::source::SystemSource;

/// List installed system font families. Android has no fontconfig, so the
/// mobile build returns an empty list (the app falls back to system fonts).
#[cfg(not(target_os = "android"))]
pub fn get_system_fonts() -> Result<Vec<String>, String> {
    let source = SystemSource::new();
    let mut font_names = source.all_families().map_err(|e| e.to_string())?;

    font_names.sort();
    font_names.dedup();

    Ok(font_names)
}

#[cfg(target_os = "android")]
pub fn get_system_fonts() -> Result<Vec<String>, String> {
    Ok(Vec::new())
}
