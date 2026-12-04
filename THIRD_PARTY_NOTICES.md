# Third-party notices

The MIT license applies to authorized original project contributions. Dependencies and generated scaffold components retain their own licenses. The versions below describe this source tree and the locally verified debug build.

## Flutter and Dart packages

Checked against the exact hosted package LICENSE files. SDK entries use Flutter 3.35.7 and Dart 3.9.2. The SDK and engine have a BSD-3-Clause base license and additional bundled notices.

| License | Packages |
| --- | --- |
| Apache-2.0 | clock 1.1.2, fake_async 1.3.3, material_color_utilities 0.11.1, rxdart 0.28.0 |
| BSD-3-Clause | args 2.7.0, async 2.13.1, boolean_selector 2.1.2, characters 1.4.0, collection 1.19.1, crypto 3.0.7 (direct), ffi 2.2.0, flutter_blue_plus 1.36.8 (direct), flutter_blue_plus_android 7.0.4, flutter_blue_plus_darwin 7.0.3, flutter_blue_plus_linux 7.0.3, flutter_blue_plus_platform_interface 7.0.0, flutter_blue_plus_web 7.0.2, flutter_lints 5.0.0 (direct), leak_tracker 11.0.2, leak_tracker_flutter_testing 3.0.10, leak_tracker_testing 3.0.2, lints 5.1.1, matcher 0.12.17, meta 1.16.0, path 1.9.1, path_provider 2.1.5 (direct), path_provider_android 2.2.20, path_provider_foundation 2.4.3, path_provider_linux 2.2.1, path_provider_platform_interface 2.1.2, path_provider_windows 2.3.0, platform 3.1.6, plugin_platform_interface 2.1.8, source_span 1.10.2, stack_trace 1.12.1, stream_channel 2.1.4, string_scanner 1.4.1, term_glyph 1.2.2, test_api 0.7.6, typed_data 1.4.0, vector_math 2.2.0, vm_service 15.2.0, web 1.1.1, xdg_directories 1.1.0 |
| Flutter SDK | flutter 0.0.0 (direct), flutter_test 0.0.0 (direct), flutter_web_plugins 0.0.0, sky_engine 0.0.0 |
| MIT | cupertino_icons 1.0.9 (direct), petitparser 7.0.2, xml 6.6.1 |
| MPL-2.0 | bluez 0.8.3, dbus 0.7.14 |

Keep the applicable copyright notices and license texts with any redistributed copies. Apache-2.0 components can have additional NOTICE and modification obligations. When distributing binaries containing MPL-2.0 files, provide the corresponding covered source under MPL-2.0 and tell recipients how to obtain it. The Linux dependencies appear in the Pub lockfile; their presence in future binaries must be evaluated by target. [Versioned BLE plugin license](https://pub.dev/packages/flutter_blue_plus/versions/1.36.8/license) · [Flutter licensing FAQ](https://docs.flutter.dev/resources/faq) · [MPL distribution guidance](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)

## Android debug runtime

Resolved from Gradle's debugRuntimeClasspath. Apache-2.0 metadata comes from local Maven POMs, including Guava's parent POM. The Flutter artifacts share one engine revision and use the Flutter engine license and component notices. The project entries in the graph are the Android implementations of flutter_blue_plus and path_provider listed above.

| Maven group | Artifacts | License |
| --- | --- | --- |
| androidx.activity | activity 1.8.1 | Apache-2.0 |
| androidx.annotation | annotation 1.9.1, annotation-experimental 1.4.0, annotation-jvm 1.9.1 | Apache-2.0 |
| androidx.arch.core | core-common 2.2.0, core-runtime 2.2.0 | Apache-2.0 |
| androidx.collection | collection 1.1.0 | Apache-2.0 |
| androidx.concurrent | concurrent-futures 1.1.0 | Apache-2.0 |
| androidx.core | core 1.13.1, core-ktx 1.13.1 | Apache-2.0 |
| androidx.customview | customview 1.0.0 | Apache-2.0 |
| androidx.fragment | fragment 1.7.1 | Apache-2.0 |
| androidx.interpolator | interpolator 1.0.0 | Apache-2.0 |
| androidx.lifecycle | lifecycle-common 2.7.0, lifecycle-common-java8 2.7.0, lifecycle-livedata 2.7.0, lifecycle-livedata-core 2.7.0, lifecycle-livedata-core-ktx 2.7.0, lifecycle-process 2.7.0, lifecycle-runtime 2.7.0, lifecycle-viewmodel 2.7.0, lifecycle-viewmodel-savedstate 2.7.0 | Apache-2.0 |
| androidx.loader | loader 1.0.0 | Apache-2.0 |
| androidx.profileinstaller | profileinstaller 1.3.1 | Apache-2.0 |
| androidx.savedstate | savedstate 1.2.1 | Apache-2.0 |
| androidx.startup | startup-runtime 1.1.1 | Apache-2.0 |
| androidx.tracing | tracing 1.2.0 | Apache-2.0 |
| androidx.versionedparcelable | versionedparcelable 1.1.1 | Apache-2.0 |
| androidx.viewpager | viewpager 1.0.0 | Apache-2.0 |
| androidx.window | window 1.2.0, window-java 1.2.0 | Apache-2.0 |
| androidx.window.extensions.core | core 1.0.0 | Apache-2.0 |
| com.getkeepsafe.relinker | relinker 1.4.5 | Apache-2.0 |
| com.google.guava | listenablefuture 1.0 | Apache-2.0 |
| io.flutter | arm64_v8a_debug 1.0.0-035316565ad77281a75305515e4682e6c4c6f7ca, armeabi_v7a_debug 1.0.0-035316565ad77281a75305515e4682e6c4c6f7ca, flutter_embedding_debug 1.0.0-035316565ad77281a75305515e4682e6c4c6f7ca, x86_64_debug 1.0.0-035316565ad77281a75305515e4682e6c4c6f7ca | Flutter engine and bundled notices |
| org.jetbrains | annotations 23.0.0 | Apache-2.0 |
| org.jetbrains.kotlin | kotlin-stdlib 2.1.0, kotlin-stdlib-common 2.1.0, kotlin-stdlib-jdk7 1.8.20, kotlin-stdlib-jdk8 1.8.20 | Apache-2.0 |
| org.jetbrains.kotlinx | kotlinx-coroutines-android 1.7.1, kotlinx-coroutines-bom 1.7.1, kotlinx-coroutines-core 1.7.1, kotlinx-coroutines-core-jvm 1.7.1 | Apache-2.0 |

The source tree includes the Gradle wrapper scripts and JAR supplied by the Flutter 3.35.7 scaffold. The bundled JAR is Gradle 2.10, as identified by its build receipt. The wrapper properties select Gradle 8.12 for the Android build. The Apache-2.0 text for the redistributed wrapper is included below. Gradle 8.12, Android Gradle Plugin 8.9.1 and Kotlin Gradle plugin 2.1.0 are build tools with Apache-2.0 base licenses; their distributions may include separate component notices. Obtain the Android SDK under its own terms. [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) · [Gradle license](https://github.com/gradle/gradle/blob/master/LICENSE)

The locally built debug APK includes a Flutter notices bundle. Review the exact release graph and carry the applicable native and engine notices alongside any binary distribution.

## Redistributed scaffold license texts

### Gradle wrapper — Apache License 2.0

```text
                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS
```

### Flutter scaffold — BSD 3-Clause

```text
Copyright 2014 The Flutter Authors. All rights reserved.

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above
      copyright notice, this list of conditions and the following
      disclaimer in the documentation and/or other materials provided
      with the distribution.
    * Neither the name of Google Inc. nor the names of its
      contributors may be used to endorse or promote products derived
      from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR
ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
