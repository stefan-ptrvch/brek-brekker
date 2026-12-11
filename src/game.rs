use bevy::prelude::*;

pub struct SpawnUI;

impl Plugin for SpawnUI {
    fn build(&self, app: &mut App) {
        app.add_systems(Startup, (spawn_pole, spawn_man, spawn_letters));
    }
}

pub fn spawn_pole() {}
pub fn spawn_man() {}
pub fn spawn_letters() {}
