use bevy::prelude::*;

pub struct SetupPlugin;

impl Plugin for SetupPlugin {
    fn build(&self, app: &mut App) {
        app.add_plugins(DefaultPlugins);
        app.add_systems(Startup, setup);
    }
}

fn setup(mut commands: Commands, mut query: Query<&mut Window>) {
    for mut window in &mut query {
        window.title = "Brek Brekker".to_string();
        window.resizable = false;
    }
    commands.spawn(Camera2d);
}
