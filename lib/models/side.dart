/// 画面のどちら側のプレイヤーか。
enum Side {
  left,
  right;

  Side get opponent => this == Side.left ? Side.right : Side.left;
}
