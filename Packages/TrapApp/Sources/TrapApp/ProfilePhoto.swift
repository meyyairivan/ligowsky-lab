import SwiftUI
import TrapCore
import TrapDesign
import TrapPlatform
import UIKit

/// The shooter's profile photo: one square JPEG in Application Support/ProfilePhotos (`profile.jpg` since ADR-021; an
/// install that had accounts may also hold one per account id), protected until the phone is first unlocked, never
/// synced or sent anywhere. Whatever the picker hands over is decoded and redrawn here,
/// so only a plain image is ever stored (CLAUDE.md rule 12).
enum ProfilePhoto {
    /// Stored side in pixels: sharp on a 3x screen at the 96 pt the Profile page shows.
    static let side: CGFloat = 512

    enum Problem: UserFacingError, Equatable {
        case notAnImage
        case notSaved
        var message: String {
            switch self {
            case .notAnImage: return "That file is not a photo the app can use."
            case .notSaved: return "The photo could not be saved on this device."
            }
        }
        var recovery: String? { self == .notAnImage ? "Choose another photo." : "Free some space, then try again." }
    }

    /// The id of the profile's photo (ADR-021): one photo, whoever uses the phone.
    static let profileID = "profile"

    /// Application Support/ProfilePhotos.
    static var defaultFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ProfilePhotos", isDirectory: true)
    }

    /// The file for `accountID`; nil when the id has nothing usable in it.
    static func url(for accountID: String, in folder: URL? = defaultFolder) -> URL? {
        let safe = accountID.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        guard !safe.isEmpty else { return nil }
        return folder?.appendingPathComponent("\(safe).jpg")
    }

    static func load(for accountID: String, in folder: URL? = defaultFolder) -> UIImage? {
        guard let url = url(for: accountID, in: folder), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    /// An install that had an account: its photo becomes the profile's, unless the profile already has one.
    static func adopt(from accountID: String, to id: String = profileID, in folder: URL? = defaultFolder) {
        guard let a = url(for: accountID, in: folder), let b = url(for: id, in: folder), a != b else { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: a.path), !fm.fileExists(atPath: b.path) else { return }
        try? fm.moveItem(at: a, to: b)                                  // the profile starts without a photo otherwise
    }

    /// Removes every photo (Settings → Erase all data). Throws when one is left.
    static func removeAll(in folder: URL? = defaultFolder) throws {
        guard let folder, FileManager.default.fileExists(atPath: folder.path) else { return }
        for f in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: f)
        }
    }

    /// Crops `data` to its centre square, scales it to `side` and saves it for `accountID`.
    @discardableResult
    static func save(_ data: Data, for accountID: String, in folder: URL? = defaultFolder) throws -> UIImage {
        guard let picked = UIImage(data: data), picked.size.width > 0, picked.size.height > 0 else { throw Problem.notAnImage }
        let edge = min(picked.size.width, picked.size.height)
        let scale = side / edge
        let drawn = CGSize(width: picked.size.width * scale, height: picked.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            picked.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2,
                                   width: drawn.width, height: drawn.height))
        }
        guard let jpeg = square.jpegData(compressionQuality: 0.85), let url = url(for: accountID, in: folder) else { throw Problem.notSaved }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try jpeg.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            TrapLog.auth.error("profile photo not saved: \(String(describing: error), privacy: .public)")
            throw Problem.notSaved
        }
        return square
    }

    static func remove(for accountID: String, in folder: URL? = defaultFolder) {
        guard let url = url(for: accountID, in: folder) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// The round avatar: the photo when there is one, the initials on the brand fill otherwise.
@MainActor
struct AvatarView: View {
    var photo: UIImage?
    var initials: String
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Text(initials)
                    .font(BWFont.display(size: size * 0.44)).foregroundStyle(BW.onAccent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BW.accentFill)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(BW.glassBorder, lineWidth: BWMetrics.rule))
    }
}
