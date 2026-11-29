<h3 align="center">
	ayu dark — tema Rofi del entorno
</h3>

<p align="center">
	Paleta única <a href="https://github.com/ayu-theme/vscode-ayu">ayu dark</a> compartida con
	barra, terminal y prompt. Estructura basada en
	<a href="https://github.com/catppuccin/rofi">Catppuccin — Deathemonic Theme</a>.
</p>

## Usage

1. Instalar el entorno (copia `configs/` a `~/.config`)
```sh
./postInstall.sh
```

2. Los temas viven en `configs/rofi/themes/` — el activo es `ayu-dark.rasi`
   (seleccionado desde `config.rasi`).

3. Open Rofi with your Shortcutmanager (in this case sxhkd)
```sh
super + {d,r,p,s}
	sh $HOME/.config/rofi/bin/{launcher,runner,powermenu,screenshot}
```

### Keybinds
Key | Action |
|---|---|
|Meta + D | Open the Launcher |
|Meta + R| Open the Run Menu (Run Commands without opening a terminal)|
|Meta + P | Open the Powermenu |
|Meta + S | Open the Screenshot Menu |

## 💝 Thanks to

- [Deathemonic](https://github.com/Deathemonic)
- [justTOBBI](https://github.com/justTOBBI)

&nbsp;

<p align="center">
	<img src="https://raw.githubusercontent.com/catppuccin/catppuccin/main/assets/footers/gray0_ctp_on_line.svg?sanitize=true" />
</p>

<p align="center">
	Copyright &copy; 2021-present <a href="https://github.com/catppuccin" target="_blank">Catppuccin Org</a>
</p>

<p align="center">
	<a href="https://github.com/catppuccin/catppuccin/blob/main/LICENSE"><img src="https://img.shields.io/static/v1.svg?style=for-the-badge&label=License&message=MIT&logoColor=d9e0ee&colorA=363a4f&colorB=b7bdf8"/></a>
</p>
