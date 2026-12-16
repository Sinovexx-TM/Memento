////////////////////////////////////////////////////////////////////////////////
//
// Copyright (c) 2020 Ripose
//
// This file is part of Memento.
//
// Memento is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 2 of the License.
//
// Memento is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Memento.  If not, see <https://www.gnu.org/licenses/>.
//
////////////////////////////////////////////////////////////////////////////////

#pragma once

namespace Constants
{

namespace Links
{

constexpr const char *GITHUB_API = "https://api.github.com/repos/ripose-jp/memento/releases/latest";
constexpr const char *GITHUB_RELEASES = "https://github.com/ripose-jp/memento/releases";

/* Fork: SinoSensei's highlight helper (highlight_server.py, started by the
 * Yomitan overlay): known %, whole embedded tracks, furigana and more. The
 * only place its address is written; QML reads it as Features.helperUrl. */
constexpr const char *HELPER = "http://127.0.0.1:8766";

} // Links

} // Constants
