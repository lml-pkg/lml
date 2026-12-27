// Host-side helper only. Rewrite private copies, before Full LTO, using the
// LLVM API: opt -force-attribute=uwtable would only request synchronous CFI.
#include <llvm/Bitcode/BitcodeReader.h>
#include <llvm/Bitcode/BitcodeWriter.h>
#include <llvm/IR/Module.h>
#include <llvm/IR/Verifier.h>
#include <llvm/Support/FileSystem.h>
#include <llvm/Support/MemoryBuffer.h>
#include <llvm/Support/raw_ostream.h>

int main(int argc, char **argv) {
    using namespace llvm;
    ExitOnError check("unwind: ");
    for (int i = 1; i < argc; ++i) {
        LLVMContext context;
        auto input = check(errorOrToExpected(MemoryBuffer::getFile(argv[i])));
        auto module = check(parseBitcodeFile(input->getMemBufferRef(), context));
        for (auto &f : *module)
            if (!f.isDeclaration() && !f.hasFnAttribute(Attribute::Naked))
                f.setUWTableKind(UWTableKind::Async);
        if (verifyModule(*module, &errs()))
            return 1;
        std::error_code ec;
        raw_fd_ostream out(std::to_string(i) + ".bc", ec, sys::fs::CD_CreateNew);
        if (ec) {
            errs() << ec.message() << '\n';
            return 1;
        }
        WriteBitcodeToFile(*module, out);
        out.close();
        if (out.has_error())
            return 1;
    }
}
