// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TouchDawn",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "TouchDawn",
            path: "Sources/TouchDawn"
            // Le funzioni private di DFRFoundation NON vengono linkate staticamente:
            // si caricano a runtime con dlopen/dlsym in DFR/DFRBridge.swift. Così la
            // build non dipende dalla presenza del framework privato e l'app degrada
            // con grazia su macchine senza Touch Bar / senza DFRFoundation.
            // Vedi Sources/TouchDawn/DFR/DFRFoundation.h per la documentazione delle API.
        )
    ]
)
