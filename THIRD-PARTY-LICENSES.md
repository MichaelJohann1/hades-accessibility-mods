# Third-Party Licenses

This project incorporates the following third-party components:

## MinHook

The Minimalistic API Hooking Library for x64/x86

- **License**: BSD 2-Clause
- **Copyright**: (C) 2009-2017 Tsuda Kageyu
- **Source**: https://github.com/TsudaKageyu/minhook

```
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions
are met:

 1. Redistributions of source code must retain the above copyright
    notice, this list of conditions and the following disclaimer.
 2. Redistributions in binary form must reproduce the above copyright
    notice, this list of conditions and the following disclaimer in the
    documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED
TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A
PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER
OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## ModUtil v2.10.0

Hades Modding Utility Library

- **License**: MIT
- **Copyright**: (C) 2020 Andre Issa
- **Source**: https://github.com/SGG-Modding/ModUtil

```
MIT License

Copyright (c) 2020 Andre Issa

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Tolk

Screen reader abstraction library. Shipped as a binary DLL (`Tolk.dll`) with releases and loaded at runtime by the accessibility layer. Not included in source form.

- **License**: GNU Lesser General Public License, version 3.0 (LGPL-3.0)
- **Copyright**: (C) 2014-2016 Davy Kager
- **Source**: https://github.com/dkager/tolk
- **Full license text**: https://www.gnu.org/licenses/lgpl-3.0.txt (the LGPL-3.0 incorporates the GNU GPL-3.0: https://www.gnu.org/licenses/gpl-3.0.txt)

Tolk is free software: you may redistribute it and/or modify it under the terms of
the GNU Lesser General Public License as published by the Free Software Foundation,
either version 3 of the License, or (at your option) any later version. It is
distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without
even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
See the GNU LGPL for more details.

## NVDA Controller Client

Client library for the NVDA screen reader, part of NonVisual Desktop Access (NVDA).
Shipped as a binary DLL (`nvdaControllerClient64.dll`) with releases and loaded at
runtime (by Tolk) to send speech to NVDA. Not included in source form.

- **License**: GNU General Public License, version 2 (GPL-2.0)
- **Copyright**: (C) NV Access Limited and contributors
- **Source**: https://github.com/nvaccess/nvda
- **Full license text**: https://www.gnu.org/licenses/old-licenses/gpl-2.0.txt

This library is free software: you may redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software Foundation.
It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY. See
the GNU GPL for more details.

---

The accessibility layer itself is licensed under the GNU General Public License v3.0
(see `LICENSE.txt`). Complete corresponding source is available at
https://github.com/MichaelJohann1/hades-accessibility-mods.
