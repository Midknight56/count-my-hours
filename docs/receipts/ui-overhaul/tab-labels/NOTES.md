# Count My Hours Android: tab labels at a large text size

At 320 dp with a true 200% text size the four tab labels were tiny: they stopped growing at 1.1 times. They are now
drawn two by two (Week, Stubs / Record, More) at full size, as the board draws them and as Signed First does. At normal
text sizes nothing changes: the four tabs sit on one row.

The cost: the bar is about twice as tall at a large text size, so less of the screen shows above it.

| What | File |
| --- | --- |
| Week and More, before and after, light | `android-320-text200-light-before-after.png` |
| The same, dark | `android-320-text200-dark-before-after.png` |

`TabBarLargeTextTest` failed first (one row), and passes now. The old test that capped a tab label at 1.1 times was
removed from `FrameTest`, as Signed First did.
