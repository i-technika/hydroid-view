// Makes the views of golden/data/ with the C API, and wants them where Android puts them.
// golden/README.md says what the lines of those files are.

#include <gtest/gtest.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <map>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "hydroid_view.h"

namespace {

constexpr int32_t kGone = 8;
constexpr int32_t kSizeMask = 0x00ffffff;

// What is between commas, the empty ones too.
std::vector<std::string> split(const std::string& text, size_t count) {
  std::vector<std::string> parts;
  for (size_t from = 0; from != std::string::npos;) {
    const size_t comma = text.find(',', from);
    parts.push_back(text.substr(from, comma - from));
    from = comma == std::string::npos ? comma : comma + 1;
  }
  if (count != 0 && parts.size() != count) {
    throw std::invalid_argument(text + " is not " + std::to_string(count) + " values");
  }
  return parts;
}

int32_t toInt(const std::string& text) {
  size_t used = 0;
  const auto value = static_cast<int32_t>(std::stol(text, &used));
  if (used != text.size()) throw std::invalid_argument(text + " is not a number");
  return value;
}

// Any number of them for a count of 0.
std::vector<int32_t> toInts(const std::string& text, size_t count) {
  std::vector<int32_t> values;
  for (const std::string& part : split(text, count)) values.push_back(toInt(part));
  return values;
}

float toFloat(const std::string& text) {
  char* end = nullptr;
  const float value = std::strtof(text.c_str(), &end);
  if (text.empty() || *end != '\0') throw std::invalid_argument(text + " is not a number");
  return value;
}

// The Leaf of Tree.kt, or any other view.
class Node {
 public:
  Node(size_t level, hydroid_view_kind kind) : depth(level) {
    hydroid_view_callbacks callbacks{};
    if (kind == HYDROID_VIEW_KIND_VIEW) {
      callbacks.on_measure = [](void* self, int32_t width, int32_t height) {
        static_cast<Node*>(self)->measure(width, height);
      };
      callbacks.get_baseline = [](void* self) { return static_cast<Node*>(self)->baseline_; };
    }
    view = hydroid_view_create(kind, &callbacks, this);
  }
  Node(const Node&) = delete;
  Node& operator=(const Node&) = delete;
  ~Node() {
    if (params_) hydroid_view_params_destroy(params_);
    hydroid_view_destroy(view);
  }

  // Applies the tokens that are left of a line, and gives the view the params of those.
  void apply(std::istringstream& in) {
    for (std::string token; in >> token;) apply(token);
    if (!params_) return;
    hydroid_view_set_layout_params(view, params_);
    hydroid_view_params_destroy(std::exchange(params_, nullptr));
  }

  std::string frame() const {
    return std::to_string(get(HYDROID_VIEW_LEFT)) + ',' + std::to_string(get(HYDROID_VIEW_TOP)) +
           ',' + std::to_string(get(HYDROID_VIEW_RIGHT)) + ',' +
           std::to_string(get(HYDROID_VIEW_BOTTOM));
  }

  int32_t get(hydroid_view_attr attr) const { return hydroid_view_get_int(view, attr); }

  size_t depth;
  hydroid_view* view;
  Node* parent = nullptr;

 private:
  void apply(const std::string& token);

  void measure(int32_t widthSpec, int32_t heightSpec) {
    const int32_t width = hydroid_view_resolve_size_and_state(
        std::max(width_, get(HYDROID_VIEW_MINIMUM_WIDTH)), widthSpec, 0);
    const int32_t got = std::max(width & kSizeMask, 1);
    const int32_t height = area_ == 0 ? height_ : (area_ + got - 1) / got;
    hydroid_view_set_measured_dimension(
        view, width,
        hydroid_view_resolve_size_and_state(std::max(height, get(HYDROID_VIEW_MINIMUM_HEIGHT)),
                                            heightSpec, 0));
  }

  // For the tokens after the one that makes them.
  hydroid_view_layout_params* params_ = nullptr;
  int32_t width_ = 0;
  int32_t height_ = 0;
  int32_t area_ = 0;
  int32_t baseline_ = -1;
};

void Node::apply(const std::string& token) {
  const std::string rest = token.substr(1);
  const size_t equals = rest.find('=');
  const bool hasKey = equals != std::string::npos;
  if (hasKey != (std::strchr("ifwxabrgcd", token[0]) != nullptr)) {
    throw std::invalid_argument("What is " + token + '?');
  }
  if (std::strchr("abrgcdR", token[0]) && !params_) {
    throw std::invalid_argument("There are no params for " + token);
  }
  const int32_t key = hasKey ? toInt(rest.substr(0, equals)) : 0;
  const std::string value = hasKey ? rest.substr(equals + 1) : rest;
  switch (token[0]) {
    case 'L': {
      const auto leaf = toInts(rest, 4);
      width_ = leaf.at(0);
      height_ = leaf.at(1);
      area_ = leaf.at(2);
      baseline_ = leaf.at(3);
      hydroid_view_request_layout(view);
      return;
    }
    case 'l':
      if (!rest.empty()) throw std::invalid_argument("What is " + token + '?');
      hydroid_view_request_layout(view);
      return;
    case 'i': hydroid_view_set_int(view, static_cast<hydroid_view_attr>(key), toInt(value)); return;
    case 'f':
      hydroid_view_set_float(view, static_cast<hydroid_view_attr>(key), toFloat(value));
      return;
    case 'P': {
      const auto sides = toInts(rest, 4);
      hydroid_view_set_padding(view, sides.at(0), sides.at(1), sides.at(2), sides.at(3));
      return;
    }
    case 'Q': {
      const auto sides = toInts(rest, 4);
      hydroid_view_set_padding_relative(view, sides.at(0), sides.at(1), sides.at(2), sides.at(3));
      return;
    }
    case 'D': {
      const auto size = toInts(rest, 2);
      hydroid_view_linear_set_divider_size(view, size.at(0), size.at(1));
      return;
    }
    case 't': {
      const auto column = toInts(rest, 2);
      hydroid_view_table_set_column(view, static_cast<hydroid_view_table_column>(column.at(0)),
                                    column.at(1), true);
      return;
    }
    case 'I': {
      const auto ids = rest.empty() ? std::vector<int32_t>() : toInts(rest, 0);
      hydroid_view_helper_set_referenced_ids(view, ids.data(), static_cast<int32_t>(ids.size()));
      return;
    }
    case 'w':
      hydroid_view_flow_set_int(view, static_cast<hydroid_view_flow_attr>(key), toInt(value));
      return;
    case 'x':
      hydroid_view_flow_set_float(view, static_cast<hydroid_view_flow_attr>(key), toFloat(value));
      return;
    case 'p': {
      const auto size = toInts(rest, 3);
      if (params_) throw std::invalid_argument("There are params before " + token);
      params_ = hydroid_view_params_create(static_cast<hydroid_view_params_kind>(size.at(0)),
                                           size.at(1), size.at(2));
      return;
    }
    case 'a':
      hydroid_view_params_set_int(params_, static_cast<hydroid_view_params_attr>(key),
                                  toInt(value));
      return;
    case 'b':
      hydroid_view_params_set_float(params_, static_cast<hydroid_view_params_attr>(key),
                                    toFloat(value));
      return;
    case 'r': hydroid_view_params_set_rule(params_, key, toInt(value)); return;
    case 'g': {
      const auto parts = split(value, 4);
      hydroid_view_params_set_grid_spec(
          params_, key != 0,
          {toInt(parts.at(0)), toInt(parts.at(1)), toInt(parts.at(2)), toFloat(parts.at(3))});
      return;
    }
    case 'c':
      hydroid_view_params_set_constraint(params_, static_cast<hydroid_view_constraint_attr>(key),
                                         toInt(value));
      return;
    case 'd':
      hydroid_view_params_set_constraint_float(
          params_, static_cast<hydroid_view_constraint_attr>(key), toFloat(value));
      return;
    case 'R': hydroid_view_params_set_dimension_ratio(params_, rest.c_str()); return;
    default: throw std::invalid_argument("What is " + token + '?');
  }
}

// One case of a file.
class Case {
 public:
  Case() = default;
  Case(const Case&) = delete;
  Case& operator=(const Case&) = delete;
  ~Case() {
    // Parents are before their children, which leave first.
    while (!nodes_.empty()) nodes_.pop_back();
  }

  // Whether the views still are where Android has them. Throws for a line it does not know all of.
  bool run(const std::string& line) {
    std::istringstream in(line);
    std::string what;
    in >> what;
    if (hasMeasured_ != (what == "F")) {
      throw std::invalid_argument("There is something missing before " + line);
    }
    if (what == "V") {
      const auto depth = read<size_t>(in);
      // The last one before it that is one level up.
      const auto parent = std::find_if(nodes_.rbegin(), nodes_.rend(), [&](const auto& other) {
        return other->depth + 1 == depth;
      });
      if (depth > 0 && parent == nodes_.rend()) {
        throw std::invalid_argument("There is no parent for " + line);
      }
      add(in, depth, depth > 0 ? parent->get() : nullptr, -1);
    } else if (what == "A") {
      Node& parent = *nodes_.at(read<size_t>(in));
      const auto index = read<int32_t>(in);
      add(in, parent.depth + 1, &parent, index);
    } else if (what == "R") {
      remove(*nodes_.at(read<size_t>(in)));
      expectEnd(in);
    } else if (what == "B") {
      Node& node = *nodes_.at(read<size_t>(in));
      Node& parent = *nodes_.at(read<size_t>(in));
      const auto index = read<int32_t>(in);
      expectEnd(in);
      if (node.parent) remove(node);
      put(node, parent, index);
    } else if (what == "S") {
      nodes_.at(read<size_t>(in))->apply(in);
    } else if (what == "M") {
      const auto width = read<int32_t>(in);
      const auto height = read<int32_t>(in);
      const auto wantedWidth = read<int32_t>(in);
      const auto wantedHeight = read<int32_t>(in);
      expectEnd(in);
      const auto [gotWidth, gotHeight] = pass(width, height);
      hasMeasured_ = true;
      if (gotWidth != wantedWidth || gotHeight != wantedHeight) {
        problem = "measured " + std::to_string(gotWidth) + ' ' + std::to_string(gotHeight) +
                  " for " + line + frames();
        return false;
      }
    } else if (what == "F") {
      hasMeasured_ = false;
      return compare(in);
    } else {
      throw std::invalid_argument("What is " + line + '?');
    }
    return true;
  }

  // The same for the measure in this line and the frames in the next one, where hydroid-view is not
  // as Android. Then all is as Android has it with the same specs after a request, in the next
  // ones. The note may be "mixed", where some of it is still as in this one, or "bug".
  bool runDifference(const std::vector<std::string>& lines, size_t index, const std::string& note) {
    const std::vector<std::string> wanted = answerAt(lines, index);
    size_t next = index + 2;
    while (lines.at(next)[0] != 'M') ++next;
    const std::vector<std::string> requested = answerAt(lines, next);
    if (!std::equal(wanted.begin(), wanted.begin() + 2, requested.begin())) {
      throw std::invalid_argument("There is no request after " + lines[index]);
    }
    const auto [width, height] = pass(std::stoi(wanted[0]), std::stoi(wanted[1]));
    std::vector<std::string> got{wanted[0], wanted[1], std::to_string(width),
                                 std::to_string(height)};
    for (const auto& node : nodes_) got.push_back(placeOf(*node));
    if (got.size() != wanted.size() || got.size() != requested.size()) {
      throw std::invalid_argument("There are other views in " + lines[index + 1]);
    }
    if (got == wanted) {
      problem = "as Android, but in differences.txt";
      return false;
    }
    if (!note.empty() && got == requested) {
      problem = "as after a request, but " + note + " in differences.txt";
      return false;
    }
    for (size_t at = 0; at < got.size() && note != "bug"; ++at) {
      if (got[at] == requested[at] || (note == "mixed" && got[at] == wanted[at])) continue;
      problem = (at < 4 ? "measured " : "view " + std::to_string(at - 4) + " is at ") + got[at] +
                ", and not " + requested[at] + " as after a request, or " + wanted[at] + frames();
      return false;
    }
    return true;
  }

  std::string problem;

 private:
  // The specs, the size and the places.
  static std::vector<std::string> answerAt(const std::vector<std::string>& lines, size_t index) {
    std::vector<std::string> words;
    for (const size_t line : {index, index + 1}) {
      std::istringstream in(lines.at(line));
      std::string word;
      in >> word;
      while (in >> word) words.push_back(word);
    }
    return words;
  }

  template <typename T>
  static T read(std::istringstream& in) {
    T value{};
    if (!(in >> value)) throw std::invalid_argument("There is something missing in " + in.str());
    return value;
  }

  static void expectEnd(std::istringstream& in) {
    std::string rest;
    if (in >> rest) throw std::invalid_argument("What is " + rest + " in " + in.str() + '?');
  }

  // Measures the first view and lays it out, and gives the size it wants, with the state.
  std::pair<int32_t, int32_t> pass(int32_t width, int32_t height) {
    const Node& root = *nodes_.at(0);
    hydroid_view_measure(root.view, width, height);
    const int32_t gotWidth = root.get(HYDROID_VIEW_MEASURED_WIDTH_AND_STATE);
    const int32_t gotHeight = root.get(HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE);
    hydroid_view_layout(root.view, 0, 0, gotWidth & kSizeMask, gotHeight & kSizeMask);
    return {gotWidth, gotHeight};
  }

  void add(std::istringstream& in, size_t depth, Node* parent, int32_t index) {
    const auto kind = static_cast<hydroid_view_kind>(read<int>(in));
    nodes_.push_back(std::make_unique<Node>(depth, kind));
    nodes_.back()->apply(in);
    if (parent) put(*nodes_.back(), *parent, index);
  }

  static void put(Node& node, Node& parent, int32_t index) {
    hydroid_view_group_add(parent.view, node.view, index);
    node.parent = &parent;
  }

  static void remove(Node& node) {
    if (!node.parent) throw std::invalid_argument("A view that is in none is to leave");
    hydroid_view_group_remove(node.parent->view, node.view);
    node.parent = nullptr;
  }

  static bool isGone(const Node& node) { return node.get(HYDROID_VIEW_VISIBILITY) == kGone; }

  // Not in the first view any more, or in one that is gone.
  bool isAway(const Node& node) const {
    if (!node.parent) return &node != nodes_.front().get();
    return isGone(*node.parent) || isAway(*node.parent);
  }

  std::string placeOf(const Node& node) const {
    return isGone(node) ? "-" : isAway(node) ? "." : node.frame();
  }

  bool compare(std::istringstream& in) {
    for (size_t index = 0; index < nodes_.size(); ++index) {
      const auto wanted = read<std::string>(in);
      const std::string got = placeOf(*nodes_[index]);
      if (got == wanted) continue;
      problem =
          "view " + std::to_string(index) + " is at " + got + ", and not at " + wanted + frames();
      return false;
    }
    expectEnd(in);
    return true;
  }

  // Where all of them are, to look into what went wrong.
  std::string frames() const {
    std::string all = "\nG";
    for (const auto& node : nodes_) all += ' ' + node->frame();
    return all;
  }

  std::vector<std::unique_ptr<Node>> nodes_;
  // Where they are then comes next.
  bool hasMeasured_ = false;
};

constexpr const char* kFiles[] = {"frame",      "linear",  "relative", "table", "grid",
                                  "constraint", "helpers", "flows",    "mixed", "tables"};

// The measures of a file that golden/differences.txt has, by the tree and the number in it, and
// what it notes about them.
std::map<std::pair<size_t, size_t>, std::string> readDifferences(const std::string& name) {
  std::map<std::pair<size_t, size_t>, std::string> differences;
  std::ifstream file(HYDROID_VIEW_GOLDEN_DIR "/../differences.txt");
  if (!file) throw std::invalid_argument("There is no differences.txt");
  for (std::string line; std::getline(file, line);) {
    std::istringstream in(line);
    std::string of;
    size_t tree = 0;
    size_t measure = 0;
    std::string note;
    if (line.empty() || line[0] == '#') continue;
    if (!(in >> of >> tree >> measure) || (in >> note && note != "mixed" && note != "bug") ||
        std::find(std::begin(kFiles), std::end(kFiles), of) == std::end(kFiles)) {
      throw std::invalid_argument("What is " + line + '?');
    }
    if (of == name) differences[{tree, measure}] = note;
  }
  return differences;
}

class Golden : public testing::TestWithParam<const char*> {};

}  // namespace

TEST_P(Golden, PutsViewsWhereAndroidDoes) {
  std::ifstream file(std::string(HYDROID_VIEW_GOLDEN_DIR "/") + GetParam() + ".txt");
  ASSERT_TRUE(file);
  std::vector<std::vector<std::string>> cases;
  for (std::string line; std::getline(file, line);) {
    if (line == "C " + std::to_string(cases.size())) cases.emplace_back();
    ASSERT_FALSE(cases.empty()) << line;
    cases.back().push_back(line);
  }
  ASSERT_GT(cases.size(), 100u);

  auto differences = readDifferences(GetParam());
  std::vector<std::string> failures;
  size_t passes = 0;
  for (size_t tree = 0; tree < cases.size(); ++tree) {
    const auto& lines = cases[tree];
    // One that Android threw at.
    if (lines.at(1)[0] == 'X') {
      EXPECT_EQ(lines.size(), 2u) << lines[0];
      continue;
    }
    EXPECT_EQ(lines.back()[0], 'F') << lines[0];
    Case views;
    size_t measure = 0;
    for (size_t index = 1; index < lines.size(); ++index) {
      if (lines[index][0] == 'M') ++measure;
      const auto difference = differences.find({tree, measure});
      bool isRight = false;
      if (lines[index][0] == 'M' && difference != differences.end()) {
        isRight = views.runDifference(lines, index, difference->second);
        differences.erase(difference);
        if (isRight) ++index;
      } else {
        isRight = views.run(lines[index]);
      }
      if (isRight) {
        if (lines[index][0] == 'F') ++passes;
        continue;
      }
      std::string failure = views.problem + '\n';
      for (size_t shown = 0; shown < lines.size(); ++shown) {
        failure += (shown == index ? "> " : "") + lines[shown] + '\n';
      }
      failures.push_back(std::move(failure));
      break;
    }
  }
  // Some of the shortest are enough to look into.
  std::sort(failures.begin(), failures.end(),
            [](const auto& a, const auto& b) { return a.size() < b.size(); });
  for (size_t index = 0; index < std::min<size_t>(failures.size(), 8); ++index) {
    ADD_FAILURE() << failures[index];
  }
  EXPECT_EQ(failures.size(), 0u) << "of " << cases.size() << " cases";
  EXPECT_TRUE(failures.size() > 0 || differences.empty()) << "differences.txt has more";
  // Three layouts of most, and two more after changes.
  EXPECT_GT(passes, cases.size() * 4);
}

INSTANTIATE_TEST_SUITE_P(Layouts, Golden, testing::ValuesIn(kFiles),
                         [](const auto& test) { return std::string(test.param); });
