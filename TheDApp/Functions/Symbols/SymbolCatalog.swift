//
//  SymbolCatalog.swift
//  TheDApp
//
//  A large, categorized list of SF Symbols for the symbol picker.
//  Names that don't exist on the running iOS version are dropped automatically,
//  so a newer symbol can never show up as a blank tile.
//

import SwiftUI
import UIKit

struct SymbolCategory: Identifiable {
    let id: String
    let title: String
    let symbols: [String]
}

enum SymbolCatalog {
    /// Keeps order, removes duplicates and names this iOS version doesn't have.
    private static func valid(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { name in
            seen.insert(name).inserted && UIImage(systemName: name) != nil
        }
    }

    private static let letters: [String] =
        "abcdefghijklmnopqrstuvwxyz".map { "\($0).circle.fill" }

    private static let digits: [String] =
        (0...9).map { "\($0).circle.fill" }

    static let categories: [SymbolCategory] = [
        SymbolCategory(id: "general", title: "General", symbols: valid([
            // The original 24 come first so existing projects and the default stay the same.
            "folder.fill", "briefcase.fill", "book.fill", "graduationcap.fill", "house.fill", "heart.fill",
            "star.fill", "bolt.fill", "leaf.fill", "flame.fill", "cart.fill", "creditcard.fill",
            "airplane", "car.fill", "camera.fill", "music.note", "gamecontroller.fill", "dumbbell.fill",
            "cross.case.fill", "lightbulb.fill", "wrench.and.screwdriver.fill", "bubble.left.fill", "globe", "gift.fill",
            "folder", "tray.fill", "tray.full.fill", "archivebox.fill", "doc.fill", "doc.text.fill",
            "doc.on.doc.fill", "bookmark.fill", "tag.fill", "flag.fill", "pin.fill", "paperclip",
            "link", "key.fill", "lock.fill", "lock.open.fill", "shield.fill", "bell.fill",
            "clock.fill", "calendar", "hourglass", "alarm.fill", "checkmark.circle.fill", "xmark.circle.fill",
            "exclamationmark.triangle.fill", "exclamationmark.circle.fill", "questionmark.circle.fill", "info.circle.fill",
            "gearshape.fill", "slider.horizontal.3", "trash.fill", "pencil", "paintbrush.fill", "scissors",
            "magnifyingglass", "eye.fill", "hand.thumbsup.fill", "hand.raised.fill", "crown.fill", "trophy.fill",
            "medal.fill", "rosette", "sparkles", "wand.and.stars", "party.popper.fill", "balloon.fill",
            "target", "scope", "infinity", "flag.checkered", "pin.circle.fill", "bookmark.circle.fill"
        ])),

        SymbolCategory(id: "work", title: "Work & Money", symbols: valid([
            "briefcase", "building.2.fill", "building.columns.fill", "banknote.fill", "dollarsign.circle.fill",
            "eurosign.circle.fill", "indianrupeesign.circle.fill", "sterlingsign.circle.fill", "yensign.circle.fill",
            "bitcoinsign.circle.fill", "creditcard", "wallet.pass.fill", "chart.bar.fill", "chart.pie.fill",
            "chart.line.uptrend.xyaxis", "chart.xyaxis.line", "percent", "bag.fill", "basket.fill",
            "shippingbox.fill", "signature", "doc.plaintext.fill", "printer.fill", "envelope.fill",
            "envelope.open.fill", "phone.fill", "person.fill", "person.2.fill", "person.3.fill",
            "person.crop.circle.fill", "person.badge.plus", "person.text.rectangle.fill", "megaphone.fill",
            "calendar.badge.clock", "list.clipboard.fill", "checklist", "tablecells.fill", "scalemass.fill",
            "hammer.fill", "wrench.fill", "screwdriver.fill", "ruler.fill", "pencil.and.ruler.fill",
            "paperplane.fill", "externaldrive.fill", "server.rack", "storefront.fill", "cart.badge.plus",
            "tag.circle.fill", "gift.circle.fill", "briefcase.circle.fill", "case.fill", "lanyardcard.fill",
            "handshake.fill", "hand.raised.square.fill", "text.badge.checkmark", "list.bullet.rectangle.fill",
            "clock.badge.checkmark.fill", "chart.bar.doc.horizontal.fill", "banknote", "dollarsign.square.fill"
        ])),

        SymbolCategory(id: "home", title: "Home & Family", symbols: valid([
            "house", "house.circle.fill", "bed.double.fill", "sofa.fill", "lamp.floor.fill", "lamp.desk.fill",
            "chair.lounge.fill", "washer.fill", "dryer.fill", "refrigerator.fill", "oven.fill", "microwave.fill",
            "dishwasher.fill", "fan.fill", "fan.ceiling.fill", "spigot.fill", "shower.fill", "bathtub.fill",
            "toilet.fill", "door.left.hand.closed", "window.vertical.closed", "key.horizontal.fill",
            "stroller.fill", "figure.2.and.child.holdinghands", "figure.and.child.holdinghands",
            "figure.2", "figure.stand", "figure.stand.dress", "person.2.circle.fill", "heart.circle.fill",
            "pawprint.fill", "dog.fill", "cat.fill", "bird.fill", "fish.fill", "tortoise.fill", "hare.fill",
            "ant.fill", "ladybug.fill", "teddybear.fill", "birthday.cake.fill", "gift.fill",
            "balloon.2.fill", "party.popper", "lightbulb.fill", "lightbulb.led.fill", "powerplug.fill",
            "trash.circle.fill", "bubbles.and.sparkles.fill", "washer", "cabinet.fill", "tree.fill",
            "mailbox.fill", "shield.lefthalf.filled", "camera.metering.unknown", "video.doorbell.fill"
        ])),

        SymbolCategory(id: "food", title: "Food & Drink", symbols: valid([
            "fork.knife", "fork.knife.circle.fill", "cup.and.saucer.fill", "mug.fill", "wineglass.fill",
            "takeoutbag.and.cup.and.straw.fill", "carrot.fill", "popcorn.fill", "frying.pan.fill", "cooktop.fill",
            "waterbottle.fill", "drop.fill", "birthday.cake.fill", "fish.fill", "leaf.fill", "refrigerator.fill",
            "cart.fill", "basket.fill", "bag.fill", "cup.and.heat.waves.fill", "wineglass", "mug",
            "cup.and.saucer", "fork.knife.circle", "oven.fill", "microwave.fill", "stove.fill",
            "takeoutbag.and.cup.and.straw", "list.bullet.clipboard.fill", "flame.fill", "snowflake",
            "ice.cream.fill", "carrot", "apple.logo", "camera.macro", "pawprint.fill", "sparkles"
        ])),

        SymbolCategory(id: "health", title: "Health & Fitness", symbols: valid([
            "heart.fill", "heart.text.square.fill", "cross.fill", "cross.case.fill", "pills.fill", "pill.fill",
            "syringe.fill", "stethoscope", "bandage.fill", "lungs.fill", "brain.head.profile", "brain",
            "eye.fill", "ear.fill", "nose.fill", "mouth.fill", "figure.walk", "figure.run", "figure.yoga",
            "figure.strengthtraining.traditional", "figure.hiking", "figure.pool.swim", "figure.cooldown",
            "figure.mind.and.body", "figure.core.training", "figure.cross.training", "figure.boxing",
            "figure.dance", "figure.golf", "figure.tennis", "figure.basketball", "figure.soccer",
            "figure.badminton", "figure.climbing", "figure.skiing.downhill", "figure.surfing",
            "bicycle", "dumbbell.fill", "sportscourt.fill", "soccerball", "basketball.fill", "tennis.racket",
            "football.fill", "baseball.fill", "volleyball.fill", "cricket.ball.fill", "hockey.puck.fill",
            "trophy.fill", "medal.fill", "stopwatch.fill", "timer", "moon.zzz.fill", "waveform.path.ecg",
            "waveform.path.ecg.rectangle.fill", "drop.fill", "flame.fill", "scalemass.fill", "bed.double.fill",
            "heart.circle.fill", "staroflife.fill", "medical.thermometer.fill", "facemask.fill",
            "allergens.fill", "cross.vial.fill", "testtube.2", "ivfluid.bag.fill", "bolt.heart.fill"
        ])),

        SymbolCategory(id: "travel", title: "Travel & Transport", symbols: valid([
            "airplane", "airplane.departure", "airplane.arrival", "airplane.circle.fill", "car.fill", "car.2.fill",
            "bus.fill", "tram.fill", "train.side.front.car", "ferry.fill", "sailboat.fill", "bicycle",
            "scooter", "fuelpump.fill", "parkingsign.circle.fill", "map.fill", "mappin.and.ellipse",
            "mappin.circle.fill", "location.fill", "location.circle.fill", "signpost.right.fill",
            "globe.europe.africa.fill", "globe.asia.australia.fill", "globe.americas.fill", "suitcase.fill",
            "suitcase.cart.fill", "bag.fill", "tent.fill", "mountain.2.fill", "beach.umbrella.fill",
            "camera.fill", "binoculars.fill", "compass.drawing", "ticket.fill", "bed.double.fill",
            "building.2.fill", "road.lanes", "steeringwheel", "truck.box.fill", "box.truck.fill",
            "bolt.car.fill", "car.circle.fill", "bus.doubledecker.fill", "cablecar.fill", "helicopter",
            "airplane.up.right", "figure.walk.circle.fill", "figure.wave", "flag.fill", "map.circle.fill",
            "location.north.fill", "safari.fill", "tram.circle.fill", "pedestrian.gate.open", "fuelpump.circle.fill"
        ])),

        SymbolCategory(id: "nature", title: "Nature & Weather", symbols: valid([
            "leaf.fill", "leaf.circle.fill", "tree.fill", "camera.macro", "sun.max.fill", "sun.min.fill",
            "moon.fill", "moon.stars.fill", "cloud.fill", "cloud.sun.fill", "cloud.moon.fill", "cloud.rain.fill",
            "cloud.heavyrain.fill", "cloud.drizzle.fill", "cloud.bolt.fill", "cloud.snow.fill", "cloud.fog.fill",
            "snowflake", "wind", "tornado", "rainbow", "flame.fill", "drop.fill", "thermometer.medium",
            "thermometer.sun.fill", "thermometer.snowflake", "sunrise.fill", "sunset.fill", "humidity.fill",
            "bolt.fill", "star.fill", "sparkle", "mountain.2.fill", "water.waves", "hurricane", "aqi.low",
            "umbrella.fill", "sun.haze.fill", "moon.haze.fill", "wind.snow", "smoke.fill", "sun.horizon.fill",
            "globe.europe.africa.fill", "ladybug.fill", "ant.fill", "bird.fill", "fish.fill", "tortoise.fill",
            "hare.fill", "pawprint.fill", "carrot.fill", "atom", "moon.circle.fill", "sun.max.circle.fill",
            "cloud.circle.fill", "drop.circle.fill", "flame.circle.fill", "leaf.arrow.triangle.circlepath"
        ])),

        SymbolCategory(id: "tech", title: "Tech & Devices", symbols: valid([
            "iphone", "iphone.gen3", "ipad", "laptopcomputer", "desktopcomputer", "applewatch", "airpods",
            "headphones", "tv.fill", "appletv.fill", "hifispeaker.fill", "speaker.wave.2.fill", "keyboard",
            "keyboard.fill", "printer.fill", "video.fill", "wifi", "antenna.radiowaves.left.and.right",
            "network", "cpu.fill", "memorychip.fill", "externaldrive.fill", "internaldrive.fill",
            "opticaldisc.fill", "battery.100", "bolt.batteryblock.fill", "powerplug.fill", "qrcode",
            "barcode", "lock.shield.fill", "icloud.fill", "terminal.fill", "chevron.left.forwardslash.chevron.right",
            "curlybraces", "ladybug.fill", "server.rack", "display", "mouse.fill", "gamecontroller.fill",
            "camera.fill", "web.camera.fill", "mic.fill", "radio.fill", "dot.radiowaves.left.and.right",
            "simcard.fill", "sdcard.fill", "touchid", "faceid", "wifi.router.fill", "airtag.fill",
            "visionpro.fill", "headphones.circle.fill", "cloud.fill", "folder.badge.gearshape",
            "square.and.arrow.up.fill", "square.and.arrow.down.fill", "arrow.triangle.2.circlepath",
            "icloud.and.arrow.up.fill", "bolt.horizontal.fill", "wand.and.rays", "cube.fill", "shippingbox.circle.fill"
        ])),

        SymbolCategory(id: "media", title: "Media & Creative", symbols: valid([
            "music.note", "music.note.list", "music.quarternote.3", "guitars.fill", "pianokeys", "mic.fill",
            "headphones", "play.fill", "play.circle.fill", "film.fill", "film.stack.fill", "camera.fill",
            "photo.fill", "photo.on.rectangle.fill", "paintpalette.fill", "paintbrush.fill", "paintbrush.pointed.fill",
            "pencil.tip", "pencil.circle.fill", "theatermasks.fill", "ticket.fill", "book.closed.fill",
            "books.vertical.fill", "newspaper.fill", "text.book.closed.fill", "character.book.closed.fill",
            "quote.bubble.fill", "bubble.left.fill", "bubble.left.and.bubble.right.fill", "textformat",
            "signature", "scribble", "highlighter", "party.popper.fill", "sparkles", "crop", "camera.aperture",
            "video.circle.fill", "tv.fill", "radio.fill", "waveform", "waveform.circle.fill", "speaker.wave.3.fill",
            "music.mic", "livephoto", "rectangle.stack.fill", "square.stack.3d.up.fill", "wand.and.stars",
            "paintbrush", "eyedropper", "swatchpalette.fill", "pencil.and.scribble", "doc.richtext.fill",
            "text.quote", "textformat.abc", "bookmark.fill", "gamecontroller", "puzzlepiece.fill",
            "dice.fill", "die.face.5.fill", "suit.heart.fill", "suit.spade.fill", "suit.club.fill", "suit.diamond.fill"
        ])),

        SymbolCategory(id: "learn", title: "Education & Science", symbols: valid([
            "graduationcap.fill", "book.fill", "backpack.fill", "studentdesk", "pencil.and.ruler.fill",
            "function", "sum", "atom", "flask.fill", "testtube.2", "microscope.fill", "magnifyingglass",
            "globe", "lightbulb.fill", "brain.head.profile", "abacus.fill", "x.squareroot", "number",
            "character", "textformat.abc", "books.vertical.fill", "text.book.closed.fill", "doc.text.fill",
            "list.number", "divide", "plus.forwardslash.minus", "percent", "ruler.fill", "compass.drawing",
            "chart.bar.xaxis", "chart.xyaxis.line", "scope", "binoculars.fill", "moon.stars.fill",
            "sparkles", "bolt.fill", "leaf.fill", "tortoise.fill", "hare.fill", "globe.europe.africa.fill",
            "building.columns.fill", "person.crop.rectangle.fill", "doc.on.clipboard.fill", "checkmark.seal.fill",
            "rosette", "medal.fill", "trophy.fill", "newspaper.fill", "bookmark.fill", "pencil", "highlighter"
        ])),

        SymbolCategory(id: "shapes", title: "Shapes & Symbols", symbols: valid([
            "circle.fill", "square.fill", "triangle.fill", "diamond.fill", "hexagon.fill", "pentagon.fill",
            "octagon.fill", "seal.fill", "star.fill", "heart.fill", "suit.club.fill", "suit.diamond.fill",
            "suit.spade.fill", "suit.heart.fill", "moon.fill", "bolt.fill", "drop.fill", "flame.fill",
            "burst.fill", "sparkle", "checkmark.seal.fill", "exclamationmark.circle.fill", "plus.circle.fill",
            "minus.circle.fill", "xmark.circle.fill", "checkmark.circle.fill", "arrow.up.circle.fill",
            "arrow.down.circle.fill", "arrow.left.circle.fill", "arrow.right.circle.fill",
            "arrow.triangle.2.circlepath.circle.fill", "play.circle.fill", "pause.circle.fill", "stop.circle.fill",
            "record.circle.fill", "questionmark.circle.fill", "info.circle.fill", "at.circle.fill",
            "number.circle.fill", "dollarsign.circle.fill", "percent", "infinity.circle.fill",
            "app.fill", "rectangle.fill", "capsule.fill", "oval.fill", "rhombus.fill", "shield.fill",
            "bookmark.fill", "tag.fill", "flag.fill", "bell.fill", "location.fill", "mappin",
            "plus.square.fill", "minus.square.fill", "xmark.square.fill", "checkmark.square.fill",
            "square.grid.2x2.fill", "square.grid.3x3.fill", "circle.grid.2x2.fill", "circle.hexagongrid.fill",
            "rectangle.3.group.fill", "cube.fill", "cone.fill", "cylinder.fill", "pyramid.fill", "sphere.fill"
        ])),

        SymbolCategory(id: "letters", title: "Letters & Numbers", symbols: valid(letters + digits))
    ]

    /// Every symbol, de-duplicated, in category order. The first one is "folder.fill".
    static let all: [String] = {
        var seen = Set<String>()
        return categories.flatMap(\.symbols).filter { seen.insert($0).inserted }
    }()
}
