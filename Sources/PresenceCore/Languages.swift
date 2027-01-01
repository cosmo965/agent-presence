import Foundation

public struct Language: Equatable, Sendable {
    public let name: String
    public let icon: String

    public static func forPath(_ path: String) -> Language? {
        let file = (path as NSString).lastPathComponent.lowercased()
        if let match = byFileName[file] { return match }
        if file.hasPrefix(".env") { return Language(name: ".env", icon: "env") }
        return byExtension[(file as NSString).pathExtension]
    }

    private static let byFileName: [String: Language] = [
        "dockerfile": Language(name: "Docker", icon: "docker"),
        "makefile": Language(name: "Makefile", icon: "makefile"),
        "cmakelists.txt": Language(name: "CMake", icon: "cmake"),
        "cargo.toml": Language(name: "Cargo", icon: "cargo"),
        "package.json": Language(name: "npm", icon: "npm"),
        ".gitignore": Language(name: "Git", icon: "git"),
    ]

    private static let byExtension: [String: Language] = {
        let table: [(String, String, [String])] = [
            ("Luau", "luau", ["luau"]), ("Lua", "lua", ["lua"]), ("Swift", "swift", ["swift"]),
            ("TypeScript", "ts", ["ts", "mts", "cts"]), ("TSX", "tsx", ["tsx"]),
            ("JavaScript", "js", ["js", "mjs", "cjs"]), ("JSX", "jsx", ["jsx"]),
            ("Python", "python", ["py", "pyi"]), ("Jupyter", "jupyter", ["ipynb"]),
            ("Rust", "rust", ["rs"]), ("Go", "go", ["go"]), ("Java", "java", ["java"]),
            ("Kotlin", "kotlin", ["kt", "kts"]), ("C", "c", ["c", "h"]),
            ("C++", "cpp", ["cpp", "cc", "cxx", "hpp", "hh"]), ("C#", "csharp", ["cs"]),
            ("Objective-C", "objective-c", ["m", "mm"]), ("Metal", "metal", ["metal"]),
            ("Ruby", "ruby", ["rb"]), ("PHP", "php", ["php"]), ("Dart", "dart", ["dart"]),
            ("Elixir", "elixir", ["ex", "exs"]), ("Haskell", "haskell", ["hs"]),
            ("Scala", "scala", ["scala"]), ("Zig", "zig", ["zig"]), ("R", "r", ["r"]),
            ("Julia", "julia", ["jl"]), ("Perl", "perl", ["pl"]), ("Nix", "nix", ["nix"]),
            ("HTML", "html", ["html", "htm"]), ("CSS", "css", ["css"]),
            ("SCSS", "scss", ["scss", "sass"]), ("Less", "less", ["less"]),
            ("Vue", "vue", ["vue"]), ("Svelte", "svelte", ["svelte"]), ("Astro", "astro", ["astro"]),
            ("JSON", "json", ["json", "jsonc"]), ("YAML", "yaml", ["yml", "yaml"]),
            ("TOML", "toml", ["toml"]), ("XML", "xml", ["xml", "plist"]), ("SVG", "svg", ["svg"]),
            ("Markdown", "markdown", ["md", "markdown"]), ("MDX", "markdownx", ["mdx"]),
            ("SQL", "sql", ["sql"]), ("GraphQL", "graphql", ["graphql", "gql"]),
            ("Prisma", "prisma", ["prisma"]), ("Shell", "shell", ["sh", "bash", "zsh", "fish"]),
            ("PowerShell", "powershell", ["ps1"]), ("Batch", "bat", ["bat", "cmd"]),
            ("GLSL", "glsl", ["glsl", "vert", "frag"]), ("HLSL", "hlsl", ["hlsl"]),
            ("Solidity", "solidity", ["sol"]), ("Terraform", "terraform", ["tf"]),
            ("LaTeX", "tex", ["tex"]), ("Typst", "typst", ["typ"]), ("text", "text", ["txt"]),
            ("log", "log", ["log"]), ("Godot", "godot", ["gd"]),
        ]
        var map: [String: Language] = [:]
        for (name, icon, extensions) in table {
            for ext in extensions { map[ext] = Language(name: name, icon: icon) }
        }
        return map
    }()
}
