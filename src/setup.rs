use bevy::prelude::*;

pub struct SetupPlugin;

impl Plugin for SetupPlugin {
    fn build(&self, app: &mut App) {
        app.add_plugins(DefaultPlugins);
        app.add_systems(Startup, set_window_title);
    }
}

fn set_window_title(mut query: Query<&mut Window>) {
    for mut window in &mut query {
        window.title = "Brek Brekker".to_string();
    }
}
