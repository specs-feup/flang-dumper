// The WebAssembly tool: flang-dumper.mjs <file>
//
// WebAssembly cannot load the plugin, and Flang's own frontend library also brings in MLIR and code
// generation. This does the same as `flang-22 -fc1 -fopenmp -plugin dump-ast <file>` on x86-64
// Linux with only the parser and semantics libraries. The options below follow Flang's
// CompilerInvocation.cpp and TargetSetup.h, so check those when updating LLVM.
#include <string>

#include <llvm/ADT/StringSwitch.h>
#include <llvm/Support/FileSystem.h>
#include <llvm/Support/Path.h>
#include <llvm/Support/raw_ostream.h>

#include "flang/Parser/parsing.h"
#include "flang/Semantics/runtime-type-info.h"
#include "flang/Semantics/semantics.h"
#include "flang/Support/LangOptions.h"
#include "flang/Support/OpenMP-features.h"
#include "flang/Support/Version.h"
#include "flang/Support/default-kinds.h"
#include "flang/Version.inc"

#include "dump_ast.h"

using namespace Fortran;

// Where the build embeds Flang's intrinsic modules, such as iso_c_binding.mod
static const char *const INTRINSIC_MODULES = "/usr/include/flang";

static parser::Options parserOptions(llvm::StringRef extension, int openMPVersion) {
  parser::Options options;
  options.features.Enable(common::LanguageFeature::OpenMP);
  options.features.Enable(common::LanguageFeature::Unsigned, false);
  options.features.Enable(common::LanguageFeature::CUDA,
                          extension == "cuf" || extension == "CUF");
  options.searchDirectories = {"."};
  options.intrinsicModuleDirectories = {INTRINSIC_MODULES};
  options.isFixedForm = llvm::StringSwitch<bool>(extension)
                            .Cases({"f77", "f", "F", "ff", "for", "FOR", "fpp", "FPP"}, true)
                            .Default(false);

  bool isPreprocessed = llvm::StringSwitch<bool>(extension)
                            .Cases({"F", "FOR", "fpp", "FPP", "F90", "F95"}, true)
                            .Cases({"F03", "F08", "F18", "CUF"}, true)
                            .Default(false);
  if (isPreprocessed) {
    options.predefinitions = {{"__flang__", "1"},
                              {"__flang_major__", FLANG_VERSION_MAJOR_STRING},
                              {"__flang_minor__", FLANG_VERSION_MINOR_STRING},
                              {"__flang_patchlevel__", FLANG_VERSION_PATCHLEVEL_STRING}};
    common::setOpenMPMacro(openMPVersion, options.predefinitions);
    if (options.features.IsEnabled(common::LanguageFeature::CUDA)) {
      options.predefinitions.emplace_back("_CUDA", "1");
    }
    options.predefinitions.emplace_back("__linux__", "1");
    options.predefinitions.emplace_back("__x86_64__", "1");
    options.predefinitions.emplace_back("__x86_64", "1");
  }
  return options;
}

static void setTarget(evaluate::TargetCharacteristics &target) {
  for (int kind : {3, 4, 8}) {
    target.set_hasSubnormalFlushingControl(kind);
    target.set_hasSubnormalExceptionSupport(kind);
  }
  // The LLVM packages for Linux x86-64 are built without REAL(16)
  target.DisableType(common::TypeCategory::Real, 16);
  target.DisableType(common::TypeCategory::Complex, 16);
  target.set_compilerVersionString(common::getFlangFullVersion());
  target.set_integerKindForPointer(8);
}

static bool run(const std::string &path) {
  if (!llvm::sys::fs::is_regular_file(path)) {
    llvm::errs() << "error: " << path
                 << (llvm::sys::fs::exists(path) ? " is not a regular file\n" : " does not exist\n");
    return false;
  }

  common::LangOptions langOptions;
  langOptions.OpenMPVersion = 31;
  parser::Options options =
      parserOptions(llvm::sys::path::extension(path).ltrim('.'), langOptions.OpenMPVersion);

  parser::AllSources allSources;
  parser::AllCookedSources allCooked{allSources};
  parser::Parsing parsing{allCooked};

  // Reports why the file cannot be read or parsed
  auto fails = [&](const char *action) {
    bool stopsEarly = parsing.parseTree().has_value() && !parsing.consumedWholeFile();
    if (!parsing.messages().AnyFatalError() && !stopsEarly) {
      return false;
    }
    llvm::errs() << "error: Could not " << action << " " << path << "\n";
    parsing.messages().Emit(llvm::errs(), allCooked, /*echoSourceLine=*/true, &options.features);
    if (stopsEarly) {
      parsing.EmitMessage(llvm::errs(), parsing.finalRestingPlace(),
                          "parser FAIL (final position)", "error: ", llvm::raw_ostream::RED);
    }
    return true;
  };

  parsing.Prescan(path, options);
  if (fails("scan")) {
    return false;
  }
  parsing.Parse(llvm::outs());
  if (fails("parse")) {
    return false;
  }

  common::IntrinsicTypeDefaultKinds defaultKinds;
  semantics::SemanticsContext context{defaultKinds, options.features, langOptions, allCooked};
  context.set_searchDirectories(options.searchDirectories)
      .set_intrinsicModuleDirectories(options.intrinsicModuleDirectories);
  setTarget(context.targetCharacteristics());
  context.messages().Annex(std::move(parsing.messages()));

  semantics::Semantics semantics{context, *parsing.parseTree()};
  semantics.Perform();
  bool failed = semantics.AnyFatalError();
  if (!failed) {
    semantics.EmitMessages(llvm::errs());
    // Not dumped, but Flang does this before running the plugin and it can find more errors
    semantics::BuildRuntimeDerivedTypeTables(context);
    failed = semantics.AnyFatalError();
  }
  if (failed) {
    llvm::errs() << "error: Semantic errors in " << path << "\n";
    semantics.EmitMessages(llvm::errs());
    return false;
  }

  dumpAST(parsing);
  return true;
}

int main(int argc, char **argv) {
  if (argc != 2) {
    llvm::errs() << "Usage: flang-dumper <file>\n";
    return 1;
  }
  // The default for Emscripten's output device is to write each piece on its own
  llvm::outs().SetBufferSize(64 * 1024);
  bool success = run(argv[1]);
  llvm::outs().flush();
  return success ? 0 : 1;
}
