# Changelog

## [1.1.1](https://github.com/alexnole/terminaut.nvim/compare/v1.1.0...v1.1.1) (2026-12-21)


### Bug Fixes

* **panel:** raise floating window z-index ([81014cf](https://github.com/alexnole/terminaut.nvim/commit/81014cf2ea5334aea07398fa5f10df63b1cc85e8))

## [1.1.0](https://github.com/alexnole/terminaut.nvim/compare/v1.0.0...v1.1.0) (2026-12-21)


### Features

* add configurable floating terminal layout ([665c0fd](https://github.com/alexnole/terminaut.nvim/commit/665c0fddab93ce38208c6b737018818feb64ae0b))
* add connected borders to floating terminal layout ([cf2c20d](https://github.com/alexnole/terminaut.nvim/commit/cf2c20d8fdd300362effc6a5ea66a75e76e1dcbf))
* add floating terminal layout ([8560a76](https://github.com/alexnole/terminaut.nvim/commit/8560a761294efdac93f20ed6fd3306d06ec271e7))
* add interactive layout switching ([27ff53d](https://github.com/alexnole/terminaut.nvim/commit/27ff53dc1242cdfbe9deab00e260094f70b1dcb8))
* **keys:** add navigation actions for floating windows ([18b906a](https://github.com/alexnole/terminaut.nvim/commit/18b906aec84f9e3b652b77d7bef1003b5267a07a))
* **panel:** support sidebar position and floating navigation ([72778ae](https://github.com/alexnole/terminaut.nvim/commit/72778ae1e47247643864a2efa7f309aa990d74ad))
* **sidebar:** add position API and cycling ([913f5b3](https://github.com/alexnole/terminaut.nvim/commit/913f5b3654738796eea065558b622cb0f0139b32))
* **sidebar:** hide panel with q ([a371d13](https://github.com/alexnole/terminaut.nvim/commit/a371d13cdfef1341e76ef1ef57a8b5806144f004))


### Bug Fixes

* add separator between floating terminal and sidebar ([63993b5](https://github.com/alexnole/terminaut.nvim/commit/63993b5027e018e3433f01e7c738aee920e76bad))
* **panel:** align floating sidebar border junctions ([6ae7322](https://github.com/alexnole/terminaut.nvim/commit/6ae7322ae672a92f955b4a53a4c8ce225c42e6e5))
* **panel:** keep floating panels below other windows ([9479086](https://github.com/alexnole/terminaut.nvim/commit/9479086789504e1d50fbd529d3e27b625e44d4dc))

## 1.0.0 (2026-12-07)


### ⚠ BREAKING CHANGES

* 
* replace require("termorph") and :Termorph with require("terminaut") and :Terminaut.
* **shell:** shell now expects a table with default, detect, and profiles; string and array forms are removed.

### Features

* add terminal manager and UI ([255513d](https://github.com/alexnole/terminaut.nvim/commit/255513d1a9b60256bc850671f1442f02de1ce212))
* add termorph plugin ([c553550](https://github.com/alexnole/terminaut.nvim/commit/c553550cc1fb1ed7fd7713f98c6ec42184348a51))
* **config:** simplify shell and key contracts ([ff2743e](https://github.com/alexnole/terminaut.nvim/commit/ff2743ee8a0961199f732635a4fcfd075bde30f4))
* **shell:** add detected terminal profiles ([58d8fa6](https://github.com/alexnole/terminaut.nvim/commit/58d8fa6cc9da32ac3597ef48bef023948b3cc85f))
* **sidebar:** add terminal lifecycle keys ([62399a9](https://github.com/alexnole/terminaut.nvim/commit/62399a971ab29a5c1eeb0c49e272f5720857b346))
* **terminal:** add startup insert modes ([a79393f](https://github.com/alexnole/terminaut.nvim/commit/a79393f112f34f7d170ac978cead3fd6ed7f3767))
* **terminal:** detect running child processes ([5117339](https://github.com/alexnole/terminaut.nvim/commit/51173391a2d8fc6ba84cbc9984715a65a53621a5))
* **terminal:** infer Git Bash default icon ([6031dd1](https://github.com/alexnole/terminaut.nvim/commit/6031dd16aad719efa5799cb76b46cdf8e27f8611))
* **terminal:** show Nerd Font profile icons ([0e8df8a](https://github.com/alexnole/terminaut.nvim/commit/0e8df8abb7eb0f99d01c9f440e553a443a9b3f45))
* **terminal:** track foreground process names ([94e991f](https://github.com/alexnole/terminaut.nvim/commit/94e991fb09b96d0d897bae77540d4ede6ed57167))
* **terminal:** track macOS foreground processes ([4b70b35](https://github.com/alexnole/terminaut.nvim/commit/4b70b35450c150586007411e795291a20bd2e02b))
* **terminal:** track Windows process names ([4920557](https://github.com/alexnole/terminaut.nvim/commit/4920557470c9d424e01e584d78ca5ba8aed16955))
* **ui:** add sidebar title ([7b5e8af](https://github.com/alexnole/terminaut.nvim/commit/7b5e8af6219d7882ac165d7e5b077c60b939d567))
* **ui:** add terminal title and create button ([8696077](https://github.com/alexnole/terminaut.nvim/commit/8696077786f2be20c100ca68073eedbcea7efc52))
* **ui:** improve sidebar selection and navigation ([9ad6e18](https://github.com/alexnole/terminaut.nvim/commit/9ad6e18222386a44cfbd0fd26fc5a196d324be48))


### Bug Fixes

* **ci:** make test script executable ([06d0276](https://github.com/alexnole/terminaut.nvim/commit/06d02764ffc3f686ee6ed257ef127fac96427946))
* **commands:** reject fractional terminal positions ([8b76d07](https://github.com/alexnole/terminaut.nvim/commit/8b76d07a34736e1c516a45f97532712755a0229a))
* **config:** clarify invalid shell command errors ([ff66894](https://github.com/alexnole/terminaut.nvim/commit/ff66894ca3111534ac38538d200f03b11c013331))
* **core:** honor terminal command and env options ([866da03](https://github.com/alexnole/terminaut.nvim/commit/866da036560fd83eaae915145cecbddd772e1420))
* enter terminal mode after winbar creation ([ef14763](https://github.com/alexnole/terminaut.nvim/commit/ef14763d5ba9f7950e5a8c1cc04ead3a87077985))
* **focus:** reuse last selected terminal ([48c4801](https://github.com/alexnole/terminaut.nvim/commit/48c48014fe9dd2592ae7b9a01f45c79d14f6e48c))
* **lint:** resolve Lua callback and shadowing warnings ([58a608e](https://github.com/alexnole/terminaut.nvim/commit/58a608e2a648162c4f82d38484e538efcf576a61))
* **panel:** honor start_insert for mouse creation ([7fc3a61](https://github.com/alexnole/terminaut.nvim/commit/7fc3a6130707359571f646cb9c0760b197825cd7))
* **panel:** keep terminal prompt visible on blur ([6ab0072](https://github.com/alexnole/terminaut.nvim/commit/6ab0072ea442aae13f4d5ba91a806ea0e8bc73ea))
* **profiles:** merge Windows PowerShell fallback ([5bb2f94](https://github.com/alexnole/terminaut.nvim/commit/5bb2f940748a20b459422e4fa7ff5baadef5ffcc))
* **toggle:** restore last selected terminal ([3b841f3](https://github.com/alexnole/terminaut.nvim/commit/3b841f3aa036905f22dd3b9dd2741560514450a5))
* **ui:** allow clicks outside the sidebar ([6ed7659](https://github.com/alexnole/terminaut.nvim/commit/6ed7659bc6e26d66779e6c34b598f031d320b2fb))
* **ui:** focus sidebar on winbar click ([0a29945](https://github.com/alexnole/terminaut.nvim/commit/0a2994531ef316f0d69728ebbf5e04b6dc25e835))
* **ui:** keep files out of terminal panel ([3f90737](https://github.com/alexnole/terminaut.nvim/commit/3f90737a9d9146ce9ed95fadff012695154d041a))
* **ui:** restore terminal mode after sidebar click ([f1a9cc8](https://github.com/alexnole/terminaut.nvim/commit/f1a9cc838f76a41ca3a96c4de01a2567887c467f))


### Code Refactoring

* rename plugin to Terminaut ([8852372](https://github.com/alexnole/terminaut.nvim/commit/88523721696da74c1582763eef657645202869b1))
* restructure terminal lifecycle ([b26fa09](https://github.com/alexnole/terminaut.nvim/commit/b26fa09f05d39977459a75b43fda0a377cad10d1))
