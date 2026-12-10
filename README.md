# What is this?

Well, I stared a project in C to build a reverse-proxy/load-balancer, all was going well until I had to adhere to `keep-alive` connection rules, and I honestly got really frustrated with the whole "walking the pointer to mark boundaries in buffer to identify a request", so much so I halted my work for almost a month.

That's when I had the idea to try zig, it's syntax is closer to C but with the added benefits of revolutionary modern programming concepts like `.indexOf` and `.splitSequence`.

And so far zig really means when it says, once should not be debugging the programming language but rather the program.

I've archived the C repo, and started this new one.
