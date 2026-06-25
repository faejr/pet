# pet

little pet cat that hangs around near your mouse.
it will say things about what you are doing.

see pictures here: https://x.com/_annieversary/status/2070176370144010631

## requirements

- at least macos 26 (for FoundationModels)
- Swift 6.2
- accessibility permission (prompted on first launch, used to read the focused
  window's title)

## build & run

```sh
make run        # build release and run the bare binary
make run-debug  # build debug and run
```

## package app

build a Pet.app:

```sh
make app        # builds .build/release/Pet.app
make install    # builds it and copies it to /Applications, then launches it
```

the app is not notarized, build it urself if u want it.
