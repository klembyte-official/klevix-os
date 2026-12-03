// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Store helpers: one app shape for both sources, permission labels, and
// safe text from untrusted descriptions.

.pragma library

const FLATHUB = "https://flathub.org/api/v2"

// Categories: label, Klevix store slug, Flathub category.
const CATEGORIES = [
    { label: "All", klevix: "", flathub: "" },
    { label: "Productivity", klevix: "productivity", flathub: "office" },
    { label: "Games", klevix: "games", flathub: "game" },
    { label: "Development", klevix: "development", flathub: "development" },
    { label: "Graphics", klevix: "graphics", flathub: "graphics" },
    { label: "Audio & video", klevix: "audio-video", flathub: "audiovideo" },
    { label: "Internet", klevix: "internet", flathub: "network" },
    { label: "Communication", klevix: "communication", flathub: "network" },
    { label: "Education", klevix: "education", flathub: "education" },
    { label: "Science", klevix: "science", flathub: "science" },
    { label: "Utilities", klevix: "utilities", flathub: "utility" },
    { label: "System", klevix: "system", flathub: "system" }
]

const PERMISSIONS = {
    "network": "Internet access",
    "files:home": "Your whole Home folder",
    "files:host": "All files on this computer",
    "files:documents": "Your Documents folder",
    "files:downloads": "Your Downloads folder",
    "files:music": "Your Music folder",
    "files:pictures": "Your Pictures folder",
    "files:videos": "Your Videos folder",
    "files:removable": "USB sticks and other removable drives",
    "audio": "Play sound",
    "microphone": "Your microphone",
    "camera": "Your camera",
    "devices": "All devices (cameras, game controllers, USB)",
    "gpu": "Graphics acceleration",
    "bluetooth": "Bluetooth",
    "display": "Show windows",
    "notifications": "Show notifications",
    "background": "Run in the background",
    "autostart": "Start when you sign in",
    "secrets": "Your saved passwords (keyring)",
    "location": "Your location",
    "printing": "Printers",
    "session-bus": "Talk to other apps",
    "system-bus": "Talk to system services"
}

function permissionLabel(key) {
    return PERMISSIONS[key] || ("Other access: " + key)
}

function fromFlathub(hit) {
    return {
        id: hit.app_id || hit.id,
        name: hit.name || hit.app_id,
        summary: hit.summary || "",
        icon: hit.icon || "",
        developer: hit.developer_name || "",
        verified: !!hit.verification_verified,
        source: "flathub",
        installable: true
    }
}

function fromKlevix(a) {
    return {
        id: a.flatpak_id,
        slug: a.slug,
        name: a.name,
        summary: a.summary || "",
        icon: a.icon_url || "",
        developer: a.developer ? a.developer.name : "",
        verified: a.developer ? !!a.developer.verified : false,
        source: "klevix",
        installable: a.installable !== false && a.status === "live",
        status: a.status,
        version: a.version || "",
        download: a.download || null,
        permissions: a.permissions || [],
        rating: a.rating || null,
        storeUrl: a.store_url || ""
    }
}

// Flathub descriptions are AppStream HTML: keep paragraphs and list items as plain text.
function plainFromHtml(html) {
    if (!html) return ""
    return html
        .replace(/<li[^>]*>/gi, "\n•  ")
        .replace(/<\/(p|ul|ol)>/gi, "\n")
        .replace(/<[^>]+>/g, "")
        .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'")
        .replace(/[ \t]+/g, " ")
        .replace(/\n\s+/g, "\n")
        .replace(/\n{3,}/g, "\n\n")
        .trim()
}

// Store descriptions are untrusted Markdown: drop raw HTML and images, keep text and links.
function safeMarkdown(md) {
    if (!md) return ""
    // No images of any kind (a remote image would load when the page shows,
    // telling another host the user's address): drop inline images, turn
    // reference images into plain links, and drop autolinks to non-https.
    return md.replace(/<[^>]*>/g, "")
        .replace(/!\[[^\]]*\]\([^)]*\)/g, "")
        .replace(/!\[/g, "[")
        .replace(/^\s{0,3}\[[^\]]+\]:\s*(?!https:\/\/)\S+.*$/gm, "")
}

// Readable permissions from a Flathub app's metadata.
function flathubPermissions(p) {
    if (!p) return []
    const out = []
    const shared = p.shared || []
    const sockets = p.sockets || []
    const devices = p.devices || []
    const fs = p.filesystems || []
    if (shared.indexOf("network") >= 0) out.push("Internet access")
    if (fs.some(f => f.startsWith("host"))) out.push("All files on this computer")
    else if (fs.some(f => f.startsWith("home"))) out.push("Your whole Home folder")
    else {
        const named = { "xdg-download": "Downloads", "xdg-documents": "Documents", "xdg-music": "Music",
                        "xdg-pictures": "Pictures", "xdg-videos": "Videos" }
        for (const key in named)
            if (fs.some(f => f.startsWith(key))) out.push("Your " + named[key] + " folder")
    }
    if (devices.indexOf("all") >= 0) out.push("All devices (cameras, game controllers, USB)")
    else if (devices.indexOf("dri") >= 0) out.push("Graphics acceleration")
    if (sockets.indexOf("pulseaudio") >= 0) out.push("Play sound and use the microphone")
    if (sockets.indexOf("x11") >= 0 && sockets.indexOf("wayland") < 0) out.push("Older window system (X11)")
    if (sockets.indexOf("system-bus") >= 0) out.push("Talk to system services")
    return out
}

function formatSize(bytes) {
    if (!bytes || bytes <= 0) return ""
    const units = ["B", "KB", "MB", "GB"]
    let i = 0
    while (bytes >= 1000 && i < units.length - 1) { bytes /= 1000; i++ }
    return bytes.toFixed(i > 1 ? 1 : 0) + " " + units[i]
}
