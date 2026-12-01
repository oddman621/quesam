const std = @import("std");
const quesam = @import("quesam");
const runRaylibApp = quesam.runRaylibApp;

pub fn main(init: std.process.Init) !void {
    try runRaylibApp(init.gpa, init.io);
}


