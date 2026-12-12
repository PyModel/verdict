# Changelog

## [0.17.0](https://github.com/PyModel/verdict/compare/v0.16.0...v0.17.0) (2026-12-12)


### Bug Fixes

* **app:** point the GPU memory error at Use Recommended ([#83](https://github.com/PyModel/verdict/issues/83)) ([a0b0101](https://github.com/PyModel/verdict/commit/a0b01010961bae5f563abf84d7e1c4230682c021))

## [0.16.0](https://github.com/PyModel/verdict/compare/v0.15.0...v0.16.0) (2026-12-12)


### Bug Fixes

* **server:** fit Decider Flash on 16 GB Macs and recover from GPU out of memory ([#80](https://github.com/PyModel/verdict/issues/80)) ([b0d2370](https://github.com/PyModel/verdict/commit/b0d2370b958c389baf92300e50a60b2e84ae76c9))

## [0.15.0](https://github.com/PyModel/verdict/compare/v0.14.0...v0.15.0) (2026-12-12)


### Features

* add local decision tools and Mac automation ([#72](https://github.com/PyModel/verdict/issues/72)) ([4211db7](https://github.com/PyModel/verdict/commit/4211db732c0f572ef35a584dbad084ed90593221))
* compare local decision models on a fixed set of labeled cases ([#74](https://github.com/PyModel/verdict/issues/74)) ([77e0cea](https://github.com/PyModel/verdict/commit/77e0cea2cbee0ba86f7424c1574e333e371d8f87))
* compare local decision models on labeled JSONL batches ([#75](https://github.com/PyModel/verdict/issues/75)) ([d17c706](https://github.com/PyModel/verdict/commit/d17c7066788c43bfa7fe83ffa8dea58074699be9))


### Performance Improvements

* overlap evaluation startup with model hashing ([#76](https://github.com/PyModel/verdict/issues/76)) ([f6451ce](https://github.com/PyModel/verdict/commit/f6451ceed4ceffba8af28a1f4410d5a517926a1c))
* reuse server compilations across worktrees ([#77](https://github.com/PyModel/verdict/issues/77)) ([b345a85](https://github.com/PyModel/verdict/commit/b345a856e4b2e764c7fb3c110c28fd1425a23f44))

## [0.14.0](https://github.com/PyModel/verdict/compare/v0.13.0...v0.14.0) (2026-12-12)


### Features

* **models:** integrate local Clef 2 for text and image decisions ([#68](https://github.com/PyModel/verdict/issues/68)) ([8547053](https://github.com/PyModel/verdict/commit/8547053eedc423d633fa193549e601041698e491))
* **overview:** refresh empty state and metric tiles ([#61](https://github.com/PyModel/verdict/issues/61)) ([b7fec52](https://github.com/PyModel/verdict/commit/b7fec5278029c21cd3f2f2a2a3a54b62752154fd))


### Bug Fixes

* **release:** read app entitlements before checking notarization ([#67](https://github.com/PyModel/verdict/issues/67)) ([5dcc650](https://github.com/PyModel/verdict/commit/5dcc650fb0c7fcecf68927b15b86012c32e3a780))
* **ui:** verify Clef 2 downloads and refresh local model setup ([#70](https://github.com/PyModel/verdict/issues/70)) ([77dcf72](https://github.com/PyModel/verdict/commit/77dcf7219cbab7df1e6435be67290426332be489))


### Performance Improvements

* **build:** reuse Swift test objects for debug packages ([#71](https://github.com/PyModel/verdict/issues/71)) ([40e1aea](https://github.com/PyModel/verdict/commit/40e1aea360a303c116a68366087d4029b697df73))

## [0.13.0](https://github.com/PyModel/verdict/compare/v0.12.0...v0.13.0) (2026-12-03)


### Features

* **workspace:** add image and typed questions to decision tabs ([#59](https://github.com/PyModel/verdict/issues/59)) ([c468e42](https://github.com/PyModel/verdict/commit/c468e42e9e08dc63356008577614539994fb57f8))


### Bug Fixes

* **overview:** center the empty request history ([#58](https://github.com/PyModel/verdict/issues/58)) ([ee81365](https://github.com/PyModel/verdict/commit/ee81365c0b54cd5cc98c37a5bb5d67e963cadbf9))

## [0.12.0](https://github.com/PyModel/verdict/compare/v0.11.0...v0.12.0) (2026-12-03)


### Bug Fixes

* keep Overview on the dashboard after clearing usage ([#55](https://github.com/PyModel/verdict/issues/55)) ([278b2b9](https://github.com/PyModel/verdict/commit/278b2b9495d5ed4fc3507feb2a41f493b48c7f5a))

## [0.11.0](https://github.com/PyModel/verdict/compare/v0.10.0...v0.11.0) (2026-12-03)


### Features

* guide first launch from Overview and manage usage history ([#52](https://github.com/PyModel/verdict/issues/52)) ([c1965da](https://github.com/PyModel/verdict/commit/c1965da47d84fbbcafa9e3d5b7c7d77bc29f12f7))

## [0.10.0](https://github.com/PyModel/verdict/compare/v0.9.0...v0.10.0) (2026-12-02)


### Features

* add opt-in isolated mode for Decider v1.3 requests ([#49](https://github.com/PyModel/verdict/issues/49)) ([6515ba2](https://github.com/PyModel/verdict/commit/6515ba2c4c01be7ccaef5a0f1a664999e66f4102))


### Bug Fixes

* keep local builds from outranking releases ([#47](https://github.com/PyModel/verdict/issues/47)) ([89412e6](https://github.com/PyModel/verdict/commit/89412e617df00e3a5fb07c5bc42a0ae503a23e87))

## [0.9.0](https://github.com/PyModel/verdict/compare/v0.8.0...v0.9.0) (2026-12-02)


### Bug Fixes

* drop the gray block and hover shading from the settings toolbar ([#45](https://github.com/PyModel/verdict/issues/45)) ([70169b1](https://github.com/PyModel/verdict/commit/70169b17a992dde72c07330cdbf24c6f8dbd0e38))

## [0.8.0](https://github.com/PyModel/verdict/compare/v0.7.0...v0.8.0) (2026-12-02)


### Bug Fixes

* keep settings panes inside their page and drop the toolbar band ([#43](https://github.com/PyModel/verdict/issues/43)) ([1cf8162](https://github.com/PyModel/verdict/commit/1cf81621e80ecb15bdd453d9cfc94c2d20dc251c))

## [0.7.0](https://github.com/PyModel/verdict/compare/v0.6.0...v0.7.0) (2026-12-02)


### Bug Fixes

* release only commits ci passed and keep test waits long ([#40](https://github.com/PyModel/verdict/issues/40)) ([6f07ff5](https://github.com/PyModel/verdict/commit/6f07ff50c77951dc997af4f61c3ce7f8bcda8c03))

## [0.6.0](https://github.com/PyModel/verdict/compare/v0.5.0...v0.6.0) (2026-12-01)


### Features

* add launch at login, a thank-you note and tidier settings ([#36](https://github.com/PyModel/verdict/issues/36)) ([1fd57b3](https://github.com/PyModel/verdict/commit/1fd57b3c15a34d48416f986a757b314d817b05ff))
* show real agent traffic on Overview ([#37](https://github.com/PyModel/verdict/issues/37)) ([f819366](https://github.com/PyModel/verdict/commit/f81936604cbbe207d8007f53dd8b552ef69e0bd7))
* unload the model when the server sits idle ([#39](https://github.com/PyModel/verdict/issues/39)) ([8baabc7](https://github.com/PyModel/verdict/commit/8baabc733fc4853a58e7690b9e4ed9cbbbc2a401))

## [0.5.0](https://github.com/PyModel/verdict/compare/v0.4.0...v0.5.0) (2026-12-01)


### Bug Fixes

* keep the update progress bar moving and split toolbar buttons ([#34](https://github.com/PyModel/verdict/issues/34)) ([ebaae06](https://github.com/PyModel/verdict/commit/ebaae06875769e0c19ae4930c2e3ffadef290155))

## [0.4.0](https://github.com/PyModel/verdict/compare/v0.3.0...v0.4.0) (2026-12-01)


### Features

* notify when a background check finds an update ([#31](https://github.com/PyModel/verdict/issues/31)) ([4374c43](https://github.com/PyModel/verdict/commit/4374c43e9f6cad74a63fc258db6f6e6f7a091f94))

## [0.3.0](https://github.com/PyModel/verdict/compare/v0.2.0...v0.3.0) (2026-12-01)


### Features

* add a Connection page above the server log ([#28](https://github.com/PyModel/verdict/issues/28)) ([96f0f32](https://github.com/PyModel/verdict/commit/96f0f321e51a5d269ff4112cf3fdbb6242bd384f))
* lay out General settings in two columns on a wide window ([#25](https://github.com/PyModel/verdict/issues/25)) ([9b239d3](https://github.com/PyModel/verdict/commit/9b239d3575dfc1082dad3f66890c75801f685b01))
* show each release's changes in the update window ([#30](https://github.com/PyModel/verdict/issues/30)) ([5abeb0c](https://github.com/PyModel/verdict/commit/5abeb0c6e721206cb31ee7852e598e839af566a4))


### Bug Fixes

* close the menu before opening windows and remind of updates quietly ([#27](https://github.com/PyModel/verdict/issues/27)) ([d0a917a](https://github.com/PyModel/verdict/commit/d0a917a9fd2e8fc5f8f3fec4593b211458f8923c))

## [0.2.0](https://github.com/PyModel/verdict/compare/v0.1.0...v0.2.0) (2026-12-01)


### Features

* add a configurable offset to the download count ([#14](https://github.com/PyModel/verdict/issues/14)) ([7cd720e](https://github.com/PyModel/verdict/commit/7cd720e4b02d87718b1fd7758162ea9bb4ec54d6))
* add Decider 27B, upstream engine, and modular architecture ([#23](https://github.com/PyModel/verdict/issues/23)) ([8cbd537](https://github.com/PyModel/verdict/commit/8cbd5370b04b56338e633c24af2c7e8bbd85441c))
* count Download clicks at the edge for the site and README ([#12](https://github.com/PyModel/verdict/issues/12)) ([196e91d](https://github.com/PyModel/verdict/commit/196e91dc7f94672306db49828ce0e94cde5cdef6))
* give the disk image the app icon and a drag-to-install window ([#15](https://github.com/PyModel/verdict/issues/15)) ([3e4394c](https://github.com/PyModel/verdict/commit/3e4394cbb42ad5bba2b767e24755b43019b61b21))
* guide first launch through welcome, model and agent setup ([#18](https://github.com/PyModel/verdict/issues/18)) ([4493c49](https://github.com/PyModel/verdict/commit/4493c49b6ab7f913ba37c31d64feb24f1cd90b50))
* serve the latest disk image at verdict.pymodel.com/download ([#8](https://github.com/PyModel/verdict/issues/8)) ([eb085ae](https://github.com/PyModel/verdict/commit/eb085ae31ae00f8cc9968b29073b127641163c53))


### Bug Fixes

* close the menu bar panel when the user clicks elsewhere ([#16](https://github.com/PyModel/verdict/issues/16)) ([55686e4](https://github.com/PyModel/verdict/commit/55686e4a1322b7b5a40ba15005a1d21c179ffbc2))


### Performance Improvements

* compress the disk image with LZFSE ([#21](https://github.com/PyModel/verdict/issues/21)) ([eea5c6f](https://github.com/PyModel/verdict/commit/eea5c6ff475330f935bda2661d2731b3e9ecefbf))
* **edge:** serve download stats from the edge cache for a minute ([#20](https://github.com/PyModel/verdict/issues/20)) ([e525a38](https://github.com/PyModel/verdict/commit/e525a38224e940381bef2217f461bb7520e65936))

## 0.1.0 (2026-12-01)


### Features

* add a native dashboard, settings and agent setup ([232e00f](https://github.com/PyModel/verdict/commit/232e00ff4a275ddd5f5660855eb426046a147a45))
* add About panel, PyModel credits and GitHub update checks ([96b7d07](https://github.com/PyModel/verdict/commit/96b7d07385568ddee74750e300a9f0788c8bcee3))
* add overview usage, log viewer, server and model panels ([c690f04](https://github.com/PyModel/verdict/commit/c690f04cf8a151ec1267460d20863c2614daab21))
* add the Verdict brand asset kit ([5359222](https://github.com/PyModel/verdict/commit/53592228e6d04e627f72a9d6bb1e99ef2ef69574))
* download Decider Flash v1.3 on first launch ([a8daded](https://github.com/PyModel/verdict/commit/a8daded4476d6020f39097f35164ed29263d2cf2))
* download the model from the PyModel Hugging Face mirror ([84f1d29](https://github.com/PyModel/verdict/commit/84f1d299618f6cf641fa744c503deb11ee7675f9))
* rebuild the dashboard as a native macOS workspace ([9089716](https://github.com/PyModel/verdict/commit/9089716e6985164d77ba3df8dfeedff35648cb9b))
* redesign agent setup as tiles with numbered steps ([94e14fc](https://github.com/PyModel/verdict/commit/94e14fc9ad8f306dc8cbdb899e17c5429ab802b3))
* report issues and crashes, serve updates from verdict.pymodel.com ([6472014](https://github.com/PyModel/verdict/commit/6472014d3652bfca3963070cbb19f2882d2cadc7))
* serve other Macs on the network and sign the release DMG ([#4](https://github.com/PyModel/verdict/issues/4)) ([0a0e0e5](https://github.com/PyModel/verdict/commit/0a0e0e5d7a7bc7d818d454845e9d807f8ebccf9e))
* ship the Sparkle public key so releases update themselves ([9677902](https://github.com/PyModel/verdict/commit/9677902f609195aac836aa7f808f38c5bfd6e252))
* update through Sparkle and add an About pane ([216b0d1](https://github.com/PyModel/verdict/commit/216b0d1244433ed60d3094cac5470c7b695235a7))


### Bug Fixes

* drop duplicate mode title and menu control focus rings ([246e461](https://github.com/PyModel/verdict/commit/246e461be3eabe4ab3ccd8d7d5d4d7942b00a5d0))
* fit issue links to GitHub and stop duplicate or runaway reports ([73ed5d4](https://github.com/PyModel/verdict/commit/73ed5d4e403c2c742b12a4590caacf428d15b21a))
* harden logs, paste, snippets, updater and settings state ([05a0b3f](https://github.com/PyModel/verdict/commit/05a0b3f792f6a2d4a731e1b9fdd928c4e065b641))
* harden the model download and start releases at 0.1.0 ([#3](https://github.com/PyModel/verdict/issues/3)) ([2b68348](https://github.com/PyModel/verdict/commit/2b6834877d34867b5b6f4fdea65dc3607d560002))
* keep stray tool files out of the agent icons and the app ([23f9c47](https://github.com/PyModel/verdict/commit/23f9c4769d523c3ebf569e898c3edb971ddf51ec))
* keep supervisor tests out of the real server log ([ca423bf](https://github.com/PyModel/verdict/commit/ca423bfee08b98e70f70a0370ff421c2bfd23e79))
* link against the real SDK and rebuild the dashboard shell natively ([9105cac](https://github.com/PyModel/verdict/commit/9105cacd717be0ef282e2096fe7b7a2a913e88b4))
* report only Verdict's own crashes and keep unsent ones ([c8fc53a](https://github.com/PyModel/verdict/commit/c8fc53a9207e7d521e0d404d61dc4e5fcd828bfd))
* stop a focus loop crash and verify the update signature ([8a16b6c](https://github.com/PyModel/verdict/commit/8a16b6c32e0d545275d4463c8c2537820d6476d7))
* store imported usage in Verdict's folder to stop Downloads prompts ([a4af9fd](https://github.com/PyModel/verdict/commit/a4af9fd9d217eb1787f32f10c366519d42499210))
