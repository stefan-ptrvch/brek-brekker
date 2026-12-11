// Ok kako hocu da mi izgleda igrica?
// Na sredini ekrana se crta cica glisa i onaj djavo za besenje
// pozadina je siva, slicna kao pozadine mog IDEa
// cica glisa bele boje, mozda malo off white
// ispod toga centrirano su slova
// cica glisa + slova centrirani vertikalno
// cica glisa + slova centrirani horizontalno
// odabrana slova gore levo
// broj promasaja gore desno (ili zivota)
// congrats izadje kad se zavrsi
// you're dead izadje kad je mrtav + cica glisa x na ocima i jezik mu se vidi usta neka squiggly ili nesto
// keypress poppuje na sred ekrana i smanji se i nestane, zuckaste je boje, senf boja npr
// na esc ide resume quit new game

use bevy::prelude::*;

fn main() {
    App::new()
        .add_plugins(DefaultPlugins)
        .run();
}
