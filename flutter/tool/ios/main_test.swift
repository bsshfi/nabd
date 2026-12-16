import Foundation
let saved = #"""
{"key": "e30WO1Vr-Fzsaf-VGqapMoqY64Gr4nzkDA8mv55-aIk", "names": {"dadddd": "بابا", "mommmm": "ماما", "noraaa": "نورة"}, "fem": ["mommmm", "noraaa"], "mine": ["dadddd"], "locked": ["p:dadddd:mommmm"], "group": "العائلة"}
"""#.data(using: .utf8)!
var bad = 0
func t(_ i: String, _ a: String, _ b: String) { let r = NabdText.make(item: i, saved: saved); let ok = r?.title == a && r?.body == b; if !ok { bad += 1 }; print(ok ? "✓" : "✗", r?.title ?? "-", "|", r?.body ?? "-") }
t(#"""
{"t": "m", "k": "text", "chat": "g", "s": "noraaa", "p": "mTO4-5_Q9SCs-ONP4krKoHGofb_Sjm2Tqz4eRuB5cgzLprmD7BvbkJ4aCDYBBJN59fX9kmRpDHvSvEuq"}
"""#, "نورة · العائلة", "السلام عليكم")
t(#"""
{"t": "m", "k": "draw", "chat": "p:dadddd:noraaa", "s": "noraaa", "p": ""}
"""#, "نورة", "🎨 رسمة")
t(#"""
{"t": "m", "k": "text", "chat": "p:dadddd:mommmm", "s": "mommmm", "p": "DJwwlWhGOpEv660DdLVjvRq9FdfzuyxmjpxHcmgiGnqAba3YPC4zrYY"}
"""#, "ماما", "رسالة جديدة 🔒")
t(#"""
{"t": "m", "k": "react", "chat": "g", "s": "mommmm", "b": "zt4opFVLI-YOEAOBOTyMLHF1b8rQrmsuPpv5l401E5ok8dQ6KsfeEeeWLVlVv2F2prktWPKJmg"}
"""#, "ماما", "عطتك نجمة ⭐ على رسالتك")
t(#"""
{"t": "m", "k": "ev", "chat": "g", "s": "noraaa", "p": "2qw1xBtPWquD_hkbCE3E0Ycg-FgDjnufS9etAXDBtkt0xpucX-ioXO-YZBtEsulTXA2gR1hfRF7H3xuQ9F8", "b": "ul75TGDufyrooh-WSu1DDODNdJbnAjcxMgNxu7e4TTCmE9CmOoXdTDQg9S674AFIlYI2kLx7b6sBXplAfNbojR27OmFQjeosvkg_GA"}
"""#, "🛒 نبي من البقالة", "نورة تبي: حليب")
t(#"""
{"t": "n", "f": "mommmm", "to": "dadddd"}
"""#, "💓 ماما تناديك", "افتح نبض ورد عليها بصوت أو كتابة أو صورة أو رسمة")
let x = NabdText.make(item: #"{"t":"m","k":"text","chat":"g","s":"noraaa","p":"AAAA"}"#, saved: saved); print(x?.body == "رسالة" ? "✓ نص تالف ما يطيّح" : "✗"); if x?.body != "رسالة" { bad += 1 }
exit(bad == 0 ? 0 : 1)
